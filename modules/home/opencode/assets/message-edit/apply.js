// Подмена прошлых ответов в исходящем запросе.
//
// OpenCode собирает messages из истории на каждый запрос, и хук context
// получает их до отправки провайдеру. Меняем только этот черновик:
// в БД и в том, что видно в чате, ничего не меняется.
//
// Правка ответа: все text-парты сообщения заменяются одним блоком в конце.
// Правка размышлений: текст подмешивается первым text-партом, чтобы
// провайдер увидел его как прошлый ответ модели. Это нужно free-deepseek:
// прокси не читает reasoning_content из входящих сообщений (formatConversation
// берёт только content), а настоящий thinking-парт с подписью ломает
// Anthropic/Kimi. Поэтому «размышление» едет обычным текстом.

const TAG = "opencode-message-edit"
const REASONING = "reasoning"

const isInjected = (part) => part.type === "text" && part.metadata?.[TAG] === REASONING

export function applyEdits(messages, edits) {
  for (const message of messages) {
    if (message.role !== "assistant" || !message.id) continue
    const edit = edits.get(message.id)
    if (!edit) continue

    // Если размышление переписано, старый reasoning-парт убираем: иначе
    // провайдер, который его воспроизводит, увидит две версии мысли.
    const dropReasoning = edit.reasoning !== undefined && edit.reasoning !== ""
    const content = message.content.filter(
      (part) => !isInjected(part) && !(dropReasoning && part.type === "reasoning"),
    )
    const prefix = edit.reasoning
      ? [{ type: "text", text: `${edit.reasoning}\n\n`, metadata: { [TAG]: REASONING } }]
      : []

    if (edit.text !== undefined) {
      const kept = content.filter((part) => part.type !== "text")
      message.content = [...prefix, ...kept, { type: "text", text: edit.text }]
    } else {
      message.content = [...prefix, ...content]
    }
  }
  return messages
}
