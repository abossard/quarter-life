// What engine.js of Godot offers to the page, without a castle behind it. The title says with which arguments it runs.
class Engine {
  constructor(options) { this.options = options; window.game = this; }
  async preloadFile() {}
  async init() {}
  async start() { document.title = `in ${this.options.args.join(' ')}`; }
  requestQuit() { document.title = 'out'; this.options.onExit(); }
}
