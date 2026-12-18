(() => {
  const root = document.documentElement;
  const themeToggle = document.querySelector('.theme-toggle');
  const themeInline = document.querySelector('.theme-inline');
  const showcaseImg = document.getElementById('showcase-img');
  const showcaseCaption = document.getElementById('showcase-caption');
  const moduleTabs = document.querySelectorAll('.module-tab');

  const modules = {
    smartcare: {
      light: 'screenshots/luster-paper-smartcare.png',
      dark: 'screenshots/luster-smartcare.png',
      alt: 'Luster Smart Care showing live Mac vitals, safe cache categories, and running-app protection',
      caption: 'Live Mac vitals strip, running-app cache guards, Crash Reports, opt-in iOS Backups, and Trash-first cleanup with ⌘Z Undo.'
    },
    treemap: {
      light: 'screenshots/luster-paper-treemap.png',
      dark: 'screenshots/luster-treemap.png',
      alt: 'Luster Space Lens interactive Squarified Treemap and Large Files ledger',
      caption: 'Click any folder tile to drill into sub-items, preview files with Quick Look, or hunt >50 MB files & SHA-256 duplicates.'
    },
    devjunk: {
      light: 'screenshots/luster-paper-devjunk.png',
      dark: 'screenshots/luster-devjunk.png',
      alt: 'Luster Developer Junk inspector for Docker, Local LLMs, Homebrew, and project build caches',
      caption: 'Prune dead Docker artifacts, orphaned Ollama & HuggingFace LLM downloads, old simulators, Homebrew bottles, and stale project builds.'
    },
    apps: {
      light: 'screenshots/luster-paper-apps.png',
      dark: 'screenshots/luster-apps.png',
      alt: 'Luster Applications uninstaller with Bundle-vs-Data split and Library artifact inspection',
      caption: 'Inspect every app’s Bundle vs. Library footprint, Reset Data cleanly, remove orphaned leftovers, and toggle ~/Library/LaunchAgents.'
    },
    ports: {
      light: 'screenshots/luster-paper-ports.png',
      dark: 'screenshots/luster-ports.png',
      alt: 'Luster Live Monitor oscilloscope with native libproc Active Listening TCP Ports',
      caption: 'Watch Mach CPU & Memory pressure alongside native libproc Active TCP Ports — open localhost in browser, copy, or stop local servers safely.'
    }
  };

  let activeModule = 'smartcare';

  function renderShowcase() {
    const mod = modules[activeModule];
    if (!mod || !showcaseImg) return;
    const isDark = root.dataset.theme === 'dark';
    showcaseImg.dataset.light = mod.light;
    showcaseImg.dataset.dark = mod.dark;
    showcaseImg.src = isDark ? mod.dark : mod.light;
    showcaseImg.alt = mod.alt;
    if (showcaseCaption) showcaseCaption.textContent = mod.caption;
  }

  function setTheme(theme) {
    root.dataset.theme = theme;
    const isDark = theme === 'dark';
    const metaTheme = document.querySelector('meta[name="theme-color"]');
    if (metaTheme) metaTheme.setAttribute('content', isDark ? '#161918' : '#faf8f4');
    if (themeToggle) {
      themeToggle.setAttribute('aria-pressed', String(isDark));
      themeToggle.setAttribute('aria-label', `Switch to ${isDark ? 'Archival Paper light' : 'Matte Blackboard dark'} appearance`);
      const label = themeToggle.querySelector('.theme-label');
      if (label) label.textContent = isDark ? 'Paper' : 'Blackboard';
    }
    renderShowcase();
  }

  const toggleTheme = () => setTheme(root.dataset.theme === 'dark' ? 'light' : 'dark');
  if (themeToggle) themeToggle.addEventListener('click', toggleTheme);
  if (themeInline) themeInline.addEventListener('click', toggleTheme);

  moduleTabs.forEach((btn) => {
    btn.addEventListener('click', () => {
      const next = btn.dataset.module;
      if (!next || !modules[next]) return;
      activeModule = next;
      moduleTabs.forEach((tab) => {
        const selected = tab === btn;
        tab.classList.toggle('is-active', selected);
        tab.setAttribute('aria-selected', String(selected));
      });
      renderShowcase();
    });
  });

  document.querySelectorAll('[data-copy]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const text = btn.dataset.copy || '';
      const original = btn.textContent;
      const status = document.querySelector('.copy-status');
      try {
        await navigator.clipboard.writeText(text);
        btn.textContent = 'Copied';
        if (status && btn.classList.contains('copy-btn')) status.textContent = 'Copied to clipboard.';
        setTimeout(() => {
          btn.textContent = original;
          if (status) status.textContent = '';
        }, 1800);
      } catch {
        if (status) status.textContent = 'Select the command above to copy it.';
      }
    });
  });
})();
