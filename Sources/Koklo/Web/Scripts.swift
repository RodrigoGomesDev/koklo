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
        const block = 'p,li,h1,h2,h3,h4,h5,h6,td,th,blockquote,pre,dd,dt,figcaption,caption,div,section,article,main,body';
        if (!document.body) return [];
        const read = (root) => {
          const groups = new Map();
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
          let size = 0;
          while (walker.nextNode() && groups.size <= 800 && size < 600000) {
            const node = walker.currentNode;
            const parent = node.parentElement;
            if (!parent || !node.nodeValue.trim()) continue;
            if (parent.closest(skip) || (parent.checkVisibility && !parent.checkVisibility())) continue;
            const holder = parent.closest(block) || root;
            groups.set(holder, (groups.get(holder) || '') + node.nodeValue);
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
        const squash = (t) => fold(t).replace(/\\s+/g, ' ').trim();
        const wanted = squash(sentence).slice(0, 90);
        const blocks = [...document.querySelectorAll('p,li,h1,h2,h3,h4,h5,h6,td,th,blockquote,pre,dd,dt,figcaption,div')];
        let found = null;
        for (const el of blocks) {
          const text = squash(el.textContent || '');
          if (text.includes(wanted) && (!found || found.contains(el))) found = el;
        }
        if (!found) return false;
        found.scrollIntoView({ block: 'center' });
        if (!window.Highlight || !CSS.highlights) return true;
        const ranges = [];
        const walker = document.createTreeWalker(found, NodeFilter.SHOW_TEXT);
        while (walker.nextNode()) {
          const node = walker.currentNode;
          for (const m of node.nodeValue.matchAll(/[\\p{L}\\p{N}\\p{M}]+/gu)) {
            if (!words.some((w) => fold(m[0]).startsWith(w))) continue;
            const range = new Range();
            range.setStart(node, m.index);
            range.setEnd(node, m.index + m[0].length);
            ranges.push(range);
          }
        }
        CSS.highlights.set('koklo', new Highlight(...ranges));
        const style = document.createElement('style');
        style.textContent = '::highlight(koklo) { background-color: #CBD6E2; color: #0D1B2A; }';
        document.head.appendChild(style);
        return true;
        """

    /// The icon the page declares.
    static let icon = """
        const links = [...document.querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"]')];
        const small = links.find((l) => !/apple/.test(l.rel)) || links[0];
        return small ? small.href : '';
        """
}
