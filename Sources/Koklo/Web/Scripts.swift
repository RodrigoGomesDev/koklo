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
