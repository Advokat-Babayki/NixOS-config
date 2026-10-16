// Пилот: проверяет, что пачка из репо доезжает и грузится.
// Форма — по документации v2 (id + setup через Plugin.define).
import { Plugin } from "@opencode/plugin";

export default Plugin.define({
  id: "hello",
  async setup(ctx) {
    console.log(`hello plugin loaded in OpenCode ${ctx.app.version}`);
  },
});
