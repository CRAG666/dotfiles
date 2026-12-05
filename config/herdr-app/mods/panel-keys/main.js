// The tab bar's Files and Changes buttons as key commands (panel-keys.files,
// panel-keys.changes): show that panel, or hide it when it is already shown.
import { View, div } from "gpui-kit";
import { layout, nextCommand, run } from "herdr";

function find(node, id) {
  if (node?.id === id) return node;
  for (const child of node?.children ?? []) {
    const found = find(child, id);
    if (found) return found;
  }
  return null;
}

export default class PanelKeys extends View {
  init(_props, cx) {
    cx.spawn(async (cx) => {
      for (;;) {
        const id = await nextCommand();
        const root = layout();
        const panel = find(root, "panel");
        if (!panel) continue;
        if (!panel.hidden && find(root, "panel-body")?.active === id) run("layout.hide", { id: "panel" });
        else {
          run("layout.select", { stack: "panel-body", child: id });
          run("layout.show", { id: "panel" });
        }
        cx.notify();
      }
    });
  }

  render() {
    return div();
  }
}
