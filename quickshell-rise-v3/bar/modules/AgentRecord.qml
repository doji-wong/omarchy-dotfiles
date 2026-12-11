import QtQuick
import Quickshell.Io

// One agent's usage record, read straight off the data file that
// update.sh / collectors maintain.
Item {
  id: root
  visible: false

  property string agentId: ""
  property string path: ""
  property var record: null
  property string parsedText: ""

  FileView {
    id: agentFile
    path: root.path
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parse(text())
    onLoadFailed: root.clear()
  }

  function reload() { agentFile.reload() }

  function clear() {
    root.parsedText = ""
    root.record = null
  }

  function parse(content) {
    var text = String(content || "")
    if (root.record && text === root.parsedText) return
    try {
      var parsed = JSON.parse(text)
      root.record = parsed && typeof parsed === "object" ? parsed : null
      root.parsedText = root.record ? text : ""
    } catch (e) {
      console.warn("agents", "Ignoring bad usage record", root.path, e)
      root.clear()
    }
  }
}
