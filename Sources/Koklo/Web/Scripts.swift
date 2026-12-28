import WebKit

/// The few scripts Koklo runs in a page. They run in a world of their own, which the page cannot see or change.
@MainActor enum Scripts {
    static let world = WKContentWorld.world(name: "koklo")

    /// How far down the page is, and whether there is anything to scroll.
    static let scroll = """
        const height = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
        const scrollable = height > innerHeight * 1.2;
        return [scrollable ? Math.min(1, (scrollY + innerHeight) / height) : 1, scrollable ? 1 : 0];
        """

    /// The readable paragraphs. Fields, editors, menus and hidden parts are left out.
    static let text = """
        const skip = 'script,style,noscript,template,svg,canvas,nav,header,footer,aside,input,textarea,select,option,' +
          'button,label,dialog,[contenteditable]:not([contenteditable="false"]),[role="textbox"],' +
          '[role="navigation"],[aria-hidden="true"],[hidden]';
        const block = 'p,li,h1,h2,h3,h4,h5,h6,tr,blockquote,pre,dd,dt,figcaption,caption,div,section,article,main,body';
        if (!document.body) return [];
        const read = (root) => {
          const groups = new Map();
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
          let size = 0;
          let cell = null;
          while (walker.nextNode() && groups.size <= 800 && size < 600000) {
            const node = walker.currentNode;
            const parent = node.parentElement;
            if (!parent || !node.nodeValue.trim()) continue;
            if (parent.closest(skip) || (parent.checkVisibility && !parent.checkVisibility())) continue;
            const holder = parent.closest(block) || root;
            // A table row reads as one paragraph, its cells set apart.
            const before = groups.get(holder) || '';
            const here = parent.closest('td,th');
            groups.set(holder, before + (before && here !== cell ? ' ' : '') + node.nodeValue);
            cell = here;
            size += node.nodeValue.length;
          }
          return [...groups.values()].map((t) => t.replace(/\\s+/g, ' ').trim()).filter((t) => t.length > 1);
        };
        const main = document.querySelector('article, main, [role="main"]');
        const inside = main ? read(main) : [];
        return inside.join('').length > 600 ? inside : read(document.body);
        """

    /// Scrolls to the paragraph that holds the sentence and marks the words in it.
    static let show = """
        const fold = (t) => t.normalize('NFKD').replace(/\\p{M}/gu, '').toLowerCase();
        // Spaces are left out: a row's text has them between cells and the page does not.
        const squash = (t) => fold(t).replace(/\\s+/g, '');
        const wanted = squash(sentence).slice(0, 90);
        const blocks = [...document.querySelectorAll('p,li,h1,h2,h3,h4,h5,h6,tr,td,th,blockquote,pre,dd,dt,figcaption,div')];
        let found = null;
        for (const el of blocks) {
          const text = squash(el.textContent || '');
          if (text.includes(wanted) && (!found || found.contains(el))) found = el;
        }
        if (!found) return false;
        found.scrollIntoView({ block: 'center' });
        if (!window.Highlight || !CSS.highlights) return true;
        // The same rule as Highlight.ranges: words of one or two letters match whole, neighbours become one mark,
        // and a mark made only of short words is dropped when longer ones were searched.
        const onlyShort = !words.some((w) => w.length > 2);
        const ranges = [];
        // No words to look for: the whole paragraph is what was asked.
        if (!words.length) {
          const all = new Range();
          all.selectNodeContents(found);
          ranges.push(all);
        }
        const walker = document.createTreeWalker(found, NodeFilter.SHOW_TEXT);
        while (walker.nextNode()) {
          const node = walker.currentNode;
          const marks = [];
          for (const m of node.nodeValue.matchAll(/[\\p{L}\\p{N}\\p{M}]+/gu)) {
            const word = fold(m[0]);
            if (!words.some((w) => (w.length > 2 ? word.startsWith(w) : word === w))) continue;
            const mark = { from: m.index, to: m.index + m[0].length, carries: word.length > 2 };
            const last = marks[marks.length - 1];
            if (last && /^[ \\u00A0-]*$/.test(node.nodeValue.slice(last.to, mark.from))) {
              last.to = mark.to;
              last.carries = last.carries || mark.carries;
            } else {
              marks.push(mark);
            }
          }
          for (const mark of marks.filter((m) => m.carries || onlyShort)) {
            const range = new Range();
            range.setStart(node, mark.from);
            range.setEnd(node, mark.to);
            ranges.push(range);
          }
        }
        CSS.highlights.set('koklo', new Highlight(...ranges));
        const style = document.createElement('style');
        style.textContent = '::highlight(koklo) { background-color: #CBD6E2; color: #0D1B2A; }';
        document.head.appendChild(style);
        return true;
        """

    /// Where the page's links lead.
    static let links = """
        const found = new Set();
        for (const a of document.links) {
          if (found.size >= 1500) break;
          if (a.href.startsWith('http') && a.href.split('#')[0] !== location.href.split('#')[0]) found.add(a.href);
        }
        return [...found];
        """

    /// Puts a dot after the links that lead to something read. The dots are drawn in a closed shadow root of this
    /// world, so the page cannot tell which links have one: that would tell it what was read. The root is there
    /// even with no dot, for the same reason.
    static let mark = """
        const state = (globalThis.kokloRead ||= {});
        state.read = new Set(read);
        if (!state.place) {
          const host = document.createElement('koklo-marks');
          host.style.cssText = 'position:absolute;left:0;top:0;width:0;height:0;pointer-events:none;z-index:2147483646';
          const root = host.attachShadow({ mode: 'closed' });
          state.place = () => {
            if (!host.isConnected) document.documentElement.appendChild(host);
            const dots = [];
            const origin = host.getBoundingClientRect();
            for (const a of document.links) {
              if (dots.length >= 150) break;
              if (!state.read.has(a.href)) continue;
              const boxes = a.getClientRects();
              const box = boxes[boxes.length - 1];
              if (!box || box.width < 8 || (a.checkVisibility && !a.checkVisibility())) continue;
              const dot = document.createElement('div');
              const left = Math.min(box.right - 1, document.documentElement.clientWidth - 9) - origin.left;
              dot.style.cssText = 'position:absolute;width:7px;height:7px;border-radius:50%;background:#5B7BA8;' +
                'box-shadow:0 0 0 1.5px #fff;left:' + left + 'px;top:' + (box.top - origin.top - 3) + 'px';
              dots.push(dot);
            }
            root.replaceChildren(...dots);
            state.count = dots.length;
          };
          addEventListener('resize', () => state.place(), { passive: true });
        }
        state.place();
        return state.count;
        """

    /// Goes back to as far down as was seen before; false when that is where the page already is, or near it.
    static let resume = """
        const height = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
        const top = seen * height - innerHeight * 0.6;
        if (scrollY > innerHeight * 0.5 || top < innerHeight * 0.8) return false;
        if (go) scrollTo({ top, behavior: 'smooth' });
        return true;
        """

    /// Marks each passage where it first appears, even when it crosses parts of the page. Spaces are left out of
    /// the comparison, for they differ between the selection and the page's text.
    static let paint = """
        if (!window.Highlight || !CSS.highlights || !document.body) return 0;
        const letters = [];
        const nodes = [];
        const offsets = [];
        const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        while (walker.nextNode() && letters.length < 600000) {
          const node = walker.currentNode;
          if (node.parentElement && node.parentElement.closest('script,style,noscript,template')) continue;
          const text = node.nodeValue;
          for (let i = 0; i < text.length; i++) {
            if (/\\s/.test(text[i])) continue;
            letters.push(text[i]);
            nodes.push(node);
            offsets.push(i);
          }
        }
        const all = letters.join('');
        const ranges = [];
        for (const quote of quotes) {
          const wanted = quote.replace(/\\s+/g, '');
          const at = wanted ? all.indexOf(wanted) : -1;
          if (at < 0) continue;
          const range = new Range();
          range.setStart(nodes[at], offsets[at]);
          range.setEnd(nodes[at + wanted.length - 1], offsets[at + wanted.length - 1] + 1);
          ranges.push(range);
        }
        CSS.highlights.set('koklo-grifos', new Highlight(...ranges));
        if (!document.getElementById('koklo-grifos')) {
          const style = document.createElement('style');
          style.id = 'koklo-grifos';
          style.textContent = '::highlight(koklo-grifos) { background-color: #F6E27A; color: #0D1B2A; }';
          (document.head || document.documentElement).appendChild(style);
        }
        return ranges.length;
        """

    /// Hides the rubbed out pieces. One rule each, so that one the page no longer understands spoils no other.
    static let erase = """
        let style = document.getElementById('koklo-borracha');
        if (!style) {
          style = document.createElement('style');
          style.id = 'koklo-borracha';
          (document.head || document.documentElement).appendChild(style);
        }
        style.textContent = selectors.map((s) => s + ' { display: none !important; }').join('\\n');
        return selectors.reduce((n, s) => { try { return n + document.querySelectorAll(s).length; } catch { return n; } }, 0);
        """

    /// Outlines what is under the mouse and waits for a click: answers with a selector for it, or nothing on
    /// Escape.
    static let pick = """
        globalThis.kokloUnpick?.();
        return await new Promise((done) => {
          let under = null;
          const outline = document.createElement('style');
          outline.textContent = '[data-koklo-pick] { outline: 3px solid #5B7BA8 !important; outline-offset: -3px; ' +
            'cursor: crosshair !important; }';
          document.documentElement.appendChild(outline);
          const point = (el) => {
            under?.removeAttribute('data-koklo-pick');
            under = el && el !== document.body && el !== document.documentElement ? el : null;
            under?.setAttribute('data-koklo-pick', '');
          };
          const describe = (el) => {
            const parts = [];
            for (let at = el; at && at !== document.body && at !== document.documentElement; at = at.parentElement) {
              // A name with a run of digits is usually made anew on each load.
              if (at.id && !/\\d{3}/.test(at.id)) {
                parts.unshift('#' + CSS.escape(at.id));
                return parts.join(' > ');
              }
              let n = 1;
              for (let e = at.previousElementSibling; e; e = e.previousElementSibling) if (e.localName === at.localName) n++;
              parts.unshift(CSS.escape(at.localName) + ':nth-of-type(' + n + ')');
            }
            return ['body', ...parts].join(' > ');
          };
          const swallow = (e) => { e.preventDefault(); e.stopImmediatePropagation(); };
          const kinds = ['pointerdown', 'pointerup', 'mousedown', 'mouseup'];
          const over = (e) => point(e.target);
          const click = (e) => {
            swallow(e);
            point(e.target);
            const picked = under;
            finish(picked ? describe(picked) : null);
          };
          const key = (e) => { if (e.key === 'Escape') { swallow(e); finish(null); } };
          const finish = (answer) => {
            point(null);
            outline.remove();
            removeEventListener('mouseover', over, true);
            removeEventListener('click', click, true);
            removeEventListener('keydown', key, true);
            kinds.forEach((k) => removeEventListener(k, swallow, true));
            globalThis.kokloUnpick = null;
            done(answer);
          };
          addEventListener('mouseover', over, true);
          addEventListener('click', click, true);
          addEventListener('keydown', key, true);
          kinds.forEach((k) => addEventListener(k, swallow, true));
          globalThis.kokloUnpick = () => finish(null);
        });
        """

    static let unpick = "globalThis.kokloUnpick?.();"

    /// Notes that something was typed or chosen in the page, so its tab is not put to sleep. Search boxes
    /// don't count.
    static let typed = """
        let told = 0;
        addEventListener('input', (event) => {
          if (!event.isTrusted || Date.now() - told < 2000) return;
          const field = event.target;
          const role = field && field.getAttribute && field.getAttribute('role');
          if (field && (field.type === 'search' || ['search', 'searchbox', 'combobox'].includes(role))) return;
          told = Date.now();
          webkit.messageHandlers.typed.postMessage(true);
        }, { capture: true, passive: true });
        """

    /// True when a video or a long sound was started and not finished. Muted ones don't count.
    static let watching = """
        return [...document.querySelectorAll('video,audio')].some(
          (m) => !m.muted && !m.ended && m.currentTime > 5 && !(m.duration <= 60));
        """

    /// What the page is playing: nil when nothing sounds and nothing was paused from the sidebar.
    static let sound = """
        const all = [...document.querySelectorAll('video,audio')];
        const held = (globalThis.kokloHeld ||= new Set());
        const live = all.filter((m) => !m.paused && !m.ended);
        const list = live.length ? live : all.filter((m) => held.has(m) && !m.ended);
        if (!list.length) return null;
        const about = navigator.mediaSession && navigator.mediaSession.metadata;
        return [live.length > 0, list.every((m) => m.muted), about ? about.title : '', about ? about.artist : ''];
        """

    /// Pauses what is playing, or starts again what this paused.
    static let play = """
        const held = (globalThis.kokloHeld ||= new Set());
        if (on) {
          for (const m of held) m.play().catch(() => {});
          held.clear();
        } else {
          for (const m of document.querySelectorAll('video,audio')) {
            if (m.paused) continue;
            m.pause();
            held.add(m);
          }
        }
        """

    /// Silences the page, or gives back the sound this took.
    static let mute = """
        const quiet = (globalThis.kokloQuiet ||= new Set());
        if (on) {
          for (const m of document.querySelectorAll('video,audio')) {
            if (m.muted) continue;
            m.muted = true;
            quiet.add(m);
          }
        } else {
          for (const m of quiet) m.muted = false;
          quiet.clear();
        }
        """

    /// The icon the page declares.
    static let icon = """
        const links = [...document.querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"]')];
        const small = links.find((l) => !/apple/.test(l.rel)) || links[0];
        return small ? small.href : '';
        """
}
