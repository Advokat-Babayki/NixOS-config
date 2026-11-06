// Счётчик размышлений в заголовке блока «Thought».
//
// TUI берёт заголовок блока размышлений из текста самого размышления: если
// текст начинается с «**заголовок**» и пустой строки, заголовок виден в строке
// «Thought: <заголовок> · <длительность>» и остаётся частью сообщения.
//
// Плагин переписывает SSE-поток ответа модели (primary-запрос, любой провайдер):
//   1) в начале всплеска размышления в поток уходит пустой префикс — блок
//      заводится с фактического времени начала (честная длительность);
//   2) дельта-чанки размышления копятся;
//   3) перед первым неразмышленческим чанком уходят заголовок
//      «**N words · ~M tokens**» и накопленные чанки.
//
// В стриме usage не приходит, поэтому слова считаются точно по тексту,
// а токены — оценка по числу символов («~», ~0.268 ток/символ).

import { Plugin } from "@opencode/plugin";

const TOKENS_PER_CHAR = 0.268;

function buildTitle(text) {
  const trimmed = text.trim();
  if (!trimmed) return null;
  const words = trimmed.split(/\s+/).length;
  const tokens = Math.max(1, Math.round(text.length * TOKENS_PER_CHAR));
  const fmt = (n) => n.toLocaleString("en-US");
  return `**${fmt(words)} words · ~${fmt(tokens)} tokens**\n\n`;
}

function rewriteBody(body) {
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();
  const reader = body.getReader();
  let tail = "";
  let burst = null; // { template, held: [], text }

  const emit = (controller, text) => {
    if (text) controller.enqueue(encoder.encode(text));
  };

  const synthChunk = (template, content) => {
    const base =
      template && template.choices && template.choices[0]
        ? {
            ...template,
            choices: [
              { ...template.choices[0], delta: { reasoning_content: content }, finish_reason: null },
            ],
          }
        : {
            object: "chat.completion.chunk",
            choices: [{ index: 0, delta: { reasoning_content: content }, finish_reason: null }],
          };
    return `data: ${JSON.stringify(base)}\n\n`;
  };

  const flushBurst = (controller) => {
    if (!burst) return;
    const title = buildTitle(burst.text);
    if (title) emit(controller, synthChunk(burst.template, title));
    for (const raw of burst.held) emit(controller, raw);
    burst = null;
  };

  const handleBlock = (controller, block) => {
    let parsed = null;
    if (block.startsWith("data:")) {
      const payload = block.slice(5).trim();
      if (payload !== "[DONE]") {
        try {
          parsed = JSON.parse(payload);
        } catch {
          parsed = null;
        }
      }
    }
    const choice = parsed?.choices?.[0];
    const delta = choice?.delta;
    const rc = delta?.reasoning_content;
    if (typeof rc === "string" && rc.length > 0) {
      if (!burst) {
        burst = { template: parsed, held: [], text: "" };
        emit(controller, synthChunk(parsed, " "));
      }
      burst.held.push(`${block}\n\n`);
      burst.text += rc;
      return;
    }
    if (
      burst &&
      !block.includes("[DONE]") &&
      !delta?.content &&
      !delta?.tool_calls &&
      !choice?.finish_reason
    ) {
      burst.held.push(`${block}\n\n`);
      return;
    }
    flushBurst(controller);
    emit(controller, `${block}\n\n`);
  };

  const pump = async (controller) => {
    try {
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        tail += decoder.decode(value, { stream: true });
        let match;
        while ((match = /\r?\n\r?\n/.exec(tail)) !== null) {
          const block = tail.slice(0, match.index);
          tail = tail.slice(match.index + match[0].length);
          handleBlock(controller, block);
        }
      }
      tail += decoder.decode();
      if (tail.trim()) handleBlock(controller, tail.replace(/(?:\r?\n)+$/, ""));
      flushBurst(controller);
      controller.close();
    } catch (error) {
      try {
        flushBurst(controller);
      } catch {}
      try {
        controller.error(error);
      } catch {}
    }
  };

  return new ReadableStream({
    start(controller) {
      void pump(controller);
    },
    cancel() {
      reader.cancel().catch(() => {});
    },
  });
}

export default Plugin.define({
  id: "thought-stats",
  async setup(ctx) {
    await ctx.session.hook("http.response", (event) => {
      if (event.kind !== "primary") return;
      const response = event?.response;
      const type = response?.headers?.get("content-type") ?? "";
      if (!response?.body || !type.includes("text/event-stream")) return;
      const headers = new Headers(response.headers);
      headers.delete("content-length");
      event.response = new Response(rewriteBody(response.body), {
        status: response.status,
        statusText: response.statusText,
        headers,
      });
    });
  },
});
