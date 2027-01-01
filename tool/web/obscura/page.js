// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Put into the page by serve.mjs, never part of the app. It gives Obscura the three things Flutter needs from a
// browser and Obscura 0.2.9 lacks, and gives an assistant `desk`, which works the app by the words on it.
(() => {
  const Offscreen = window.OffscreenCanvas;
  // A browser whose OffscreenCanvas is complete (Chromium) keeps its own.
  if (Offscreen && typeof Offscreen.prototype.addEventListener !== 'function') {
    // 1. OffscreenCanvas is no event target there: a canvas outside the page does the same work.
    window.OffscreenCanvas = function OffscreenCanvas(width, height) {
      return Object.assign(document.createElement('canvas'), { width, height });
    };
    // 2. createImageBitmap answers an empty bitmap for a canvas: keep its pixels.
    const pixels = new WeakMap();
    const createBitmap = window.createImageBitmap.bind(window);
    window.createImageBitmap = async (source, ...rest) => {
      if (!(source instanceof HTMLCanvasElement)) return createBitmap(source, ...rest);
      const [x, y, width, height] = rest.length >= 4 ? rest : [0, 0, source.width, source.height];
      const bitmap = { width, height, close() { pixels.delete(bitmap); } };
      pixels.set(bitmap, source.getContext('2d').getImageData(x, y, width, height));
      return bitmap;
    };
    // 3. There is no "bitmaprenderer" context: draw the kept pixels.
    const contexts = new WeakMap();
    const getContext = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (kind, ...rest) {
      if (kind !== 'bitmaprenderer') return getContext.call(this, kind, ...rest);
      if (!contexts.has(this)) {
        const target = getContext.call(this, '2d');
        contexts.set(this, {
          canvas: this,
          transferFromImageBitmap(bitmap) {
            const kept = bitmap && pixels.get(bitmap);
            if (kept) target.putImageData(kept, 0, 0);
            bitmap?.close();
          },
        });
      }
      return contexts.get(this);
    };
    // The fields for a screen reader lie over the drawn ones; Obscura ignores the filter that hides them.
    addEventListener('DOMContentLoaded', () => {
      const style = document.createElement('style');
      style.textContent = 'flt-semantics input, flt-semantics textarea { opacity: 0 !important }';
      document.head.append(style);
    });
  }

  const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
  const wordsOf = (e) => (e.getAttribute('aria-label') || e.textContent || '').trim();
  const nodes = (selector) => [...document.querySelectorAll(selector)];
  const said = () => location.hash + nodes('flt-semantics').map(wordsOf).join('|');

  /** The one of [found] that says [words]: exactly, else at its start, else somewhere. */
  const saying = (found, words) => {
    const wanted = words.toLowerCase();
    const text = (e) => wordsOf(e).toLowerCase();
    const match = found.find((e) => text(e) === wanted) ?? found.find((e) => text(e).startsWith(wanted)) ??
      found.find((e) => text(e).includes(wanted));
    if (!match) throw new Error('nothing here says "' + words + '"; there is: ' + found.map(wordsOf).join(' | ').slice(0, 1500));
    return match;
  };

  /** Waits until what the app says has not changed for a second, at most [limit] milliseconds; answers the address. */
  const settle = async (limit = 30000) => {
    const end = performance.now() + limit;
    let last = said();
    for (let same = 0; same < 5;) {
      if (performance.now() > end) throw new Error('still changing after ' + limit + ' ms at ' + location.hash);
      await sleep(200);
      const now = said();
      same = now === last ? same + 1 : 0;
      last = now;
    }
    return location.hash;
  };

  window.desk = {
    settle,
    /** Waits for the app and has it say what it draws. To be called first after each load. */
    async ready() {
      for (let i = 0; !document.querySelector('flt-semantics-placeholder, flt-semantics'); i++) {
        if (i > 150) throw new Error('the app did not start: ' + document.body.innerText.trim().slice(0, 300));
        await sleep(200);
      }
      document.querySelector('flt-semantics-placeholder')?.click();
      return settle();
    },
    /** Presses the control that says [words]. */
    async tap(words) {
      saying(nodes('flt-semantics[role=button],flt-semantics[role=tab],flt-semantics[role=link],flt-semantics[role=checkbox],' +
        'flt-semantics[role=switch],flt-semantics[role=radio],flt-semantics[role^=menuitem],flt-semantics[flt-tappable]'), words).click();
      return settle();
    },
    /** Types [text] into the field called [name], in place of what stood there. */
    async fill(name, text) {
      const field = saying(nodes('flt-semantics input, flt-semantics textarea'), name);
      field.focus();
      await sleep(300);
      field.value = text;
      field.setSelectionRange?.(text.length, text.length);
      field.dispatchEvent(new InputEvent('input', { bubbles: true, data: text, inputType: 'insertText' }));
      return settle();
    },
  };
})();
