// A minimal Nucleus package. Copy this folder to ~/.nucleus/packages/word-count
// and run "Packages: Reload All" from the command palette.

function count(text) {
  const words = (text.match(/\S+/g) || []).length;
  const lines = text.length === 0 ? 0 : text.split("\n").length;
  return { words, lines, chars: text.length };
}

module.exports = {
  activate() {
    nucleus.commands.add("word-count:show", () => {
      const selection = nucleus.editor.getSelectedText();
      const text = selection.length > 0 ? selection : nucleus.editor.getText();
      const { words, lines, chars } = count(text);
      const scope = selection.length > 0 ? "Selection" : "File";
      nucleus.notifications.addInfo(`${scope}: ${words} words · ${lines} lines · ${chars} characters`);
    });

    nucleus.commands.add("word-count:insert-timestamp", () => {
      nucleus.editor.insertText(new Date().toISOString());
    });
  },

  deactivate() {
    console.log("word-count deactivated");
  }
};
