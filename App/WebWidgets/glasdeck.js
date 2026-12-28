// Bridge between a web widget and Glasdeck, documented in docs/web-widgets.md.
// Runs before the scripts of the widget.
(() => {
  const app = window.webkit.messageHandlers.glasdeck;
  const post = app.postMessage.bind(app);
  // The settings arrive shortly after the page has started.
  let state = { settings: null, values: {}, locale: navigator.language };
  const onSettings = new Set(), onValue = new Map();
  const call = (listener, ...args) => { try { listener(...args); } catch (error) { console.error(error); } };

  // Called by the app with everything that has changed.
  Object.defineProperty(window, "__glasdeckUpdate", { value: (change) => {
    state = { ...state, ...change };
    const root = document.documentElement;
    for (const [name, value] of Object.entries(change.theme ?? {})) root?.style.setProperty(name, value);
    if (change.settings) onSettings.forEach((listener) => call(listener, glasdeck.settings));
    if (change.values) onValue.forEach((listeners, name) => {
      if (name in change.values) listeners.forEach((listener) => call(listener, change.values[name]));
    });
  } });

  // The app sends taps itself, so that a swipe that starts on a widget still turns the page.
  Object.defineProperty(window, "__glasdeckTap", { value: (x, y) => {
    const target = document.elementFromPoint(x, y);
    if (!target) return;
    const init = { bubbles: true, cancelable: true, composed: true, view: window, clientX: x, clientY: y, button: 0 };
    target.dispatchEvent(new PointerEvent("pointerdown", { ...init, pointerType: "touch", isPrimary: true, buttons: 1 }));
    target.dispatchEvent(new PointerEvent("pointerup", { ...init, pointerType: "touch", isPrimary: true }));
    // Checks boxes and presses buttons like a real click.
    if (target instanceof HTMLElement) target.click(); else target.dispatchEvent(new MouseEvent("click", init));
  } });

  const glasdeck = Object.freeze({
    get locale() { return state.locale; },
    get settings() { return { ...state.settings }; },
    /** Calls back as soon as the settings are there and whenever the user changes a setting. */
    onSettings(listener) { onSettings.add(listener); if (state.settings) call(listener, glasdeck.settings); return () => onSettings.delete(listener); },
    /** Calls back with the value (null while there is none) now and at every measurement. */
    subscribe(name, listener) {
      if (!onValue.has(name)) onValue.set(name, new Set());
      onValue.get(name).add(listener);
      if (name in state.values) call(listener, state.values[name]);
      return () => onValue.get(name).delete(listener);
    },
    /** GET request to a server named in the manifest. */
    async fetch(url) {
      const { status, body } = await post({ kind: "fetch", url: String(url) });
      return { status, ok: status >= 200 && status < 300, text: () => body, json: () => JSON.parse(body) };
    },
    /** Opens a web page in the browser, only right after a tap. */
    async open(url) { await post({ kind: "open", url: String(url) }); },
  });
  Object.defineProperty(window, "glasdeck", { value: glasdeck });
})();
