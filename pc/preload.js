// Única ponte entre a página e o Windows: pedidos com nome, nada mais.
const { contextBridge, ipcRenderer, webUtils } = require('electron');
contextBridge.exposeInMainWorld('pcNativo', {
  pede: (c, o) => ipcRenderer.invoke('pede', c, o),
  caminho: f => webUtils.getPathForFile(f),
  ouve: f => { ipcRenderer.on('diz', (_e, m) => f(m)); },
});
