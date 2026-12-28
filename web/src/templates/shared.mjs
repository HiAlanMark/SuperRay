export const SITE_ORIGIN = 'https://superray.net';
export const APP_VERSION = '1.0.0';
export const TECH_PROVIDER_LEGAL = 'Dcom Group Limited';
export const SUPPORT_EMAIL = 'service@superray.net';
export const APP_STORE_SEARCH_URL = 'https://apps.apple.com/search?term=SuperRay';

export const PAGE_ROUTES = [
  { key: 'home', slug: '' },
  { key: 'architecture', slug: 'architecture' },
  { key: 'routing', slug: 'routing' },
  { key: 'macos', slug: 'macos' },
  { key: 'privacy', slug: 'privacy' },
  { key: 'download', slug: 'download' }
];

// Traditional Chinese uses Hong Kong SAR flag ('hk') per brand specification
export const LOCALES_META = [
  { code: 'en', htmlLang: 'en', ogLocale: 'en_US', slug: '', flag: 'us', nativeName: 'English', hreflangs: ['en'] },
  { code: 'zh-Hans', htmlLang: 'zh-CN', ogLocale: 'zh_CN', slug: 'zh-cn', flag: 'cn', nativeName: '简体中文', hreflangs: ['zh-Hans', 'zh-CN'] },
  { code: 'zh-Hant', htmlLang: 'zh-HK', ogLocale: 'zh_HK', slug: 'zh-tw', flag: 'hk', nativeName: '繁體中文', hreflangs: ['zh-Hant', 'zh-HK', 'zh-TW'] },
  { code: 'ja', htmlLang: 'ja', ogLocale: 'ja_JP', slug: 'ja', flag: 'jp', nativeName: '日本語', hreflangs: ['ja'] },
  { code: 'ko', htmlLang: 'ko', ogLocale: 'ko_KR', slug: 'ko', flag: 'kr', nativeName: '한국어', hreflangs: ['ko'] },
  { code: 'ru', htmlLang: 'ru', ogLocale: 'ru_RU', slug: 'ru', flag: 'ru', nativeName: 'Русский', hreflangs: ['ru'] },
  { code: 'es', htmlLang: 'es', ogLocale: 'es_ES', slug: 'es', flag: 'es', nativeName: 'Español', hreflangs: ['es'] },
  { code: 'fr', htmlLang: 'fr', ogLocale: 'fr_FR', slug: 'fr', flag: 'fr', nativeName: 'Français', hreflangs: ['fr'] }
];

export const SF_ICONS = {
  routingTab: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11"/><path d="M9.5 6.5L12 4l2.5 2.5"/><path d="M12 15l-6.5 4"/><path d="M5.2 16.3L5.5 19l2.7.3"/><path d="M12 15l6.5 4"/><path d="M18.8 16.3L18.5 19l-2.7.3"/></svg>',
  cubeTab: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/><polyline points="3.27 6.96 12 12.01 20.73 6.96"/><line x1="12" y1="22.08" x2="12" y2="12"/></svg>',
  globe: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3.6 9h16.8M3.6 15h16.8"/><path d="M12 3a14.5 14.5 0 0 1 0 18 14.5 14.5 0 0 1 0-18z"/></svg>',
  apple: '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor"><path d="M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.96 6.32c.64-.78 1.08-1.86.96-2.94-.93.04-2.06.62-2.72 1.4-.58.68-1.1 1.78-.96 2.84 1.04.08 2.08-.52 2.72-1.3z"/></svg>',
  qr: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7V5a2 2 0 0 1 2-2h2M17 3h2a2 2 0 0 1 2 2v2M21 17v2a2 2 0 0 1-2 2h-2M7 21H5a2 2 0 0 1-2-2v-2"/><rect x="7" y="7" width="4" height="4"/><rect x="13" y="7" width="4" height="4"/><rect x="7" y="13" width="4" height="4"/><path d="M13 13h4v4h-4z"/></svg>',
  menu: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg>',
  chevronDown: '<svg class="lang-chevron" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6 9 12 15 18 9"/></svg>',
  iphone: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="2.5" width="12" height="19" rx="2.6"/><line x1="10" y1="5.5" x2="14" y2="5.5"/><line x1="10.5" y1="18.5" x2="13.5" y2="18.5"/></svg>',
  ipad: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="2.5" width="16" height="19" rx="2.4"/><line x1="10.5" y1="18.5" x2="13.5" y2="18.5"/></svg>',
  mac: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12.5" rx="2"/><path d="M2 19.5h20"/><path d="M9 16.5l-.8 3M15 16.5l.8 3"/></svg>',
  shield: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="M9 12l2 2 4-4"/></svg>',
  server: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="6" rx="1.8"/><rect x="3" y="14" width="18" height="6" rx="1.8"/><circle cx="7" cy="7" r="1"/><circle cx="7" cy="17" r="1"/></svg>'
};

export function localeUrlPath(localeSlug, pageSlug = '') {
  const base = localeSlug ? `/${localeSlug}/` : '/';
  if (!pageSlug) return base;
  return `${base}${pageSlug.replace(/^\/+|\/+$/g, '')}/`;
}

export function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export function buildHreflangLinks(pageSlug = '') {
  const lines = [
    `  <link rel="alternate" hreflang="x-default" href="${SITE_ORIGIN}${localeUrlPath('', pageSlug)}">`
  ];
  for (const loc of LOCALES_META) {
    const href = `${SITE_ORIGIN}${localeUrlPath(loc.slug, pageSlug)}`;
    for (const hl of loc.hreflangs) {
      lines.push(`  <link rel="alternate" hreflang="${hl}" href="${href}">`);
    }
  }
  return lines.join('\n');
}

function buildJsonLd(localeMeta, t, pageKey, pageSlug, pageTitle, pageDesc) {
  const pageUrl = `${SITE_ORIGIN}${localeUrlPath(localeMeta.slug, pageSlug)}`;
  const homeUrl = `${SITE_ORIGIN}${localeUrlPath(localeMeta.slug, '')}`;

  const graph = [
    {
      '@type': 'Organization',
      '@id': `${SITE_ORIGIN}/#organization`,
      name: TECH_PROVIDER_LEGAL,
      url: SITE_ORIGIN,
      email: SUPPORT_EMAIL,
      logo: {
        '@type': 'ImageObject',
        url: `${SITE_ORIGIN}/assets/icons/icon-512.png`,
        width: 512,
        height: 512
      },
      contactPoint: {
        '@type': 'ContactPoint',
        contactType: 'technical support',
        email: SUPPORT_EMAIL,
        availableLanguage: LOCALES_META.map((l) => l.htmlLang)
      },
      description: t.seo.orgDescription
    },
    {
      '@type': 'WebSite',
      '@id': `${SITE_ORIGIN}/#website`,
      url: SITE_ORIGIN,
      name: 'SuperRay',
      inLanguage: LOCALES_META.map((l) => l.htmlLang),
      publisher: { '@id': `${SITE_ORIGIN}/#organization` }
    },
    {
      '@type': 'SoftwareApplication',
      '@id': `${SITE_ORIGIN}/#software`,
      name: 'SuperRay',
      url: homeUrl,
      softwareVersion: APP_VERSION,
      applicationCategory: 'NetworkingApplication',
      applicationSubCategory: 'Native Multi-Protocol & IP Split-Routing Client Tool',
      operatingSystem: 'iOS 17.0+, iPadOS 17.0+, macOS 14.0+',
      softwareRequirements: 'iPhone (iOS 17+), iPad (iPadOS 17+), or Mac (macOS 14+ Apple Silicon)',
      inLanguage: LOCALES_META.map((l) => l.htmlLang),
      image: `${SITE_ORIGIN}/assets/og-cover.png`,
      screenshot: [
        `${SITE_ORIGIN}/assets/screenshots/ipad-connect-light.png`,
        `${SITE_ORIGIN}/assets/screenshots/iphone-connected-light.png`,
        `${SITE_ORIGIN}/assets/screenshots/wide-routing-light.png`
      ],
      description: t.seo.description,
      featureList: t.seo.featureList,
      author: { '@id': `${SITE_ORIGIN}/#organization` },
      creator: { '@id': `${SITE_ORIGIN}/#organization` },
      downloadUrl: APP_STORE_SEARCH_URL,
      offers: {
        '@type': 'Offer',
        category: 'One-Time App Store Tool Purchase (Up to 10 Personal Devices)',
        availability: 'https://schema.org/InStock',
        url: APP_STORE_SEARCH_URL
      }
    },
    {
      '@type': 'BreadcrumbList',
      '@id': `${pageUrl}#breadcrumb`,
      itemListElement: pageSlug
        ? [
            { '@type': 'ListItem', position: 1, name: 'SuperRay', item: homeUrl },
            { '@type': 'ListItem', position: 2, name: pageTitle, item: pageUrl }
          ]
        : [{ '@type': 'ListItem', position: 1, name: 'SuperRay', item: homeUrl }]
    },
    {
      '@type': 'WebPage',
      '@id': `${pageUrl}#webpage`,
      url: pageUrl,
      name: pageTitle,
      description: pageDesc,
      inLanguage: localeMeta.htmlLang,
      isPartOf: { '@id': `${SITE_ORIGIN}/#website` },
      breadcrumb: { '@id': `${pageUrl}#breadcrumb` },
      about: { '@id': `${SITE_ORIGIN}/#software` },
      speakable: {
        '@type': 'SpeakableSpecification',
        cssSelector: ['h1', '.lead-prose', '.faq-body']
      }
    }
  ];

  // GEO Entity List for all 19 Supported Protocols on /architecture/
  if (pageKey === 'architecture' && t.protocols && Array.isArray(t.protocols.groups)) {
    const allProtos = t.protocols.groups.flatMap((g) => g.items);
    graph.push({
      '@type': 'ItemList',
      '@id': `${pageUrl}#protocols-list`,
      name: t.protocols.title,
      description: t.protocols.subtitle,
      numberOfItems: allProtos.length,
      itemListElement: allProtos.map((name, i) => ({
        '@type': 'ListItem',
        position: i + 1,
        name
      }))
    });
  }

  // GEO HowTo + FAQPage on /download/
  if (pageKey === 'download') {
    if (t.dl && Array.isArray(t.dl.steps)) {
      graph.push({
        '@type': 'HowTo',
        '@id': `${pageUrl}#quickstart`,
        name: t.dl.stepsHeading,
        step: t.dl.steps.map((st, idx) => ({
          '@type': 'HowToStep',
          position: idx + 1,
          name: st.title,
          text: st.desc
        }))
      });
    }
    graph.push({
      '@type': 'FAQPage',
      '@id': `${pageUrl}#faqpage`,
      inLanguage: localeMeta.htmlLang,
      mainEntity: t.faq.items.map((item) => ({
        '@type': 'Question',
        name: item.q,
        acceptedAnswer: { '@type': 'Answer', text: item.a }
      }))
    });
  }

  return JSON.stringify({ '@context': 'https://schema.org', '@graph': graph }, null, 2);
}

export function renderDocumentShell({ localeMeta, t, pageKey, pageSlug, pageTitle, pageDesc, mainHtml }) {
  const seoEntry = t.pageSeo && t.pageSeo[pageKey];
  const resolvedTitle = (seoEntry && seoEntry.title) || pageTitle;
  const resolvedDesc = (seoEntry && seoEntry.description) || pageDesc;

  const canonicalUrl = `${SITE_ORIGIN}${localeUrlPath(localeMeta.slug, pageSlug)}`;
  const homeHref = localeUrlPath(localeMeta.slug, '');
  const mdTwinHref = `${SITE_ORIGIN}/${pageSlug ? `${pageSlug}/` : ''}index.md`;

  const navItems = [
    { key: 'home', slug: '', label: t.pages.navHome },
    { key: 'architecture', slug: 'architecture', label: t.nav.architecture },
    { key: 'routing', slug: 'routing', label: t.pages.navRouting },
    { key: 'macos', slug: 'macos', label: t.nav.macosPro },
    { key: 'privacy', slug: 'privacy', label: t.pages.navPrivacy },
    { key: 'download', slug: 'download', label: t.pages.navDownload }
  ];

  const renderNavLinks = () =>
    navItems
      .map((item) => {
        const href = localeUrlPath(localeMeta.slug, item.slug);
        const cur = item.key === pageKey;
        return `<a class="nav-item${cur ? ' is-current' : ''}" href="${href}"${cur ? ' aria-current="page"' : ''}>${escapeHtml(item.label)}</a>`;
      })
      .join('');

  const langMenuRows = LOCALES_META.map((loc) => {
    const href = localeUrlPath(loc.slug, pageSlug);
    const active = loc.code === localeMeta.code;
    return `<a class="lang-row${active ? ' is-active' : ''}" href="${href}" data-set-locale="${loc.code}" hreflang="${loc.htmlLang}">
      <span class="lang-row-left">
        <img class="flag-img" src="/assets/flags/${loc.flag}.png" alt="${escapeHtml(loc.nativeName)}" width="20" height="13" loading="lazy">
        <span>${escapeHtml(loc.nativeName)}</span>
      </span>
      ${active ? '<span>✓</span>' : ''}
    </a>`;
  }).join('');

  const altOgLocales = LOCALES_META
    .filter((l) => l.code !== localeMeta.code)
    .map((l) => `  <meta property="og:locale:alternate" content="${l.ogLocale}">`)
    .join('\n');

  // Automatic Device-Language Matching on Default English Pages (English fallback; bots & crawlers excluded)
  const autoLocaleMatchScript =
    localeMeta.code === 'en'
      ? `
        var ua = navigator.userAgent || '';
        var isBot = /bot|crawl|spider|slurp|gptbot|oai-search|chatgpt|claudebot|perplexity|google-extended|applebot|bingpreview|lighthouse/i.test(ua);
        if (!isBot && !navigator.webdriver) {
          var pref = localStorage.getItem('superray_preferred_locale');
          if (!pref) {
            var langs = navigator.languages || [navigator.language || 'en'];
            var targetSlug = '';
            for (var i = 0; i < langs.length; i++) {
              var l = String(langs[i] || '').toLowerCase();
              if (l.indexOf('zh-hk') === 0 || l.indexOf('zh-tw') === 0 || l.indexOf('zh-mo') === 0 || l.indexOf('hant') !== -1) { targetSlug = 'zh-tw'; break; }
              if (l.indexOf('zh') === 0) { targetSlug = 'zh-cn'; break; }
              if (l.indexOf('ja') === 0) { targetSlug = 'ja'; break; }
              if (l.indexOf('ko') === 0) { targetSlug = 'ko'; break; }
              if (l.indexOf('ru') === 0) { targetSlug = 'ru'; break; }
              if (l.indexOf('es') === 0) { targetSlug = 'es'; break; }
              if (l.indexOf('fr') === 0) { targetSlug = 'fr'; break; }
              if (l.indexOf('en') === 0) { targetSlug = ''; break; }
            }
            if (targetSlug) {
              var sub = ${JSON.stringify(pageSlug ? `${pageSlug}/` : '')};
              window.location.replace('/' + targetSlug + '/' + sub + window.location.hash);
            }
          }
        }`
      : '';

  return `<!DOCTYPE html>
<html lang="${localeMeta.htmlLang}" data-locale="${localeMeta.code}" data-page="${pageKey}" dir="ltr">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <title>${escapeHtml(resolvedTitle)}</title>
  <meta name="description" content="${escapeHtml(resolvedDesc)}">
  <meta name="keywords" content="${escapeHtml(t.seo.keywords)}">
  <meta name="author" content="${TECH_PROVIDER_LEGAL}">
  <meta name="application-name" content="SuperRay">
  <meta name="apple-mobile-web-app-title" content="SuperRay">
  <meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1, max-video-preview:-1">
  <meta name="theme-color" content="#f5f6f9" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#07080c" media="(prefers-color-scheme: dark)">

  <link rel="canonical" href="${canonicalUrl}">
${buildHreflangLinks(pageSlug)}
  <link rel="sitemap" type="application/xml" title="Sitemap" href="${SITE_ORIGIN}/sitemap.xml">
  <link rel="alternate" type="text/markdown" href="${mdTwinHref}" title="SuperRay Page Markdown (GEO)">
  <link rel="alternate" type="text/markdown" href="${SITE_ORIGIN}/llms.txt" title="SuperRay LLM Index">
  <link rel="alternate" type="text/markdown" href="${SITE_ORIGIN}/llms-full.txt" title="SuperRay Full LLM Reference">

  <meta property="og:type" content="website">
  <meta property="og:site_name" content="SuperRay">
  <meta property="og:title" content="${escapeHtml(resolvedTitle)}">
  <meta property="og:description" content="${escapeHtml(resolvedDesc)}">
  <meta property="og:url" content="${canonicalUrl}">
  <meta property="og:locale" content="${localeMeta.ogLocale}">
${altOgLocales}
  <meta property="og:image" content="${SITE_ORIGIN}/assets/og-cover.png">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta property="og:image:alt" content="SuperRay — Native Multi-Protocol & IP Split-Routing Client for iPhone, iPad & Mac">

  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:title" content="${escapeHtml(resolvedTitle)}">
  <meta name="twitter:description" content="${escapeHtml(resolvedDesc)}">
  <meta name="twitter:image" content="${SITE_ORIGIN}/assets/og-cover.png">
  <meta name="twitter:image:alt" content="SuperRay — Native Multi-Protocol & IP Split-Routing Client for iPhone, iPad & Mac">

  <link rel="icon" type="image/svg+xml" href="/favicon.svg">
  <link rel="apple-touch-icon" sizes="180x180" href="/apple-touch-icon.png">
  <link rel="manifest" href="/manifest.webmanifest">
  <link rel="stylesheet" href="/assets/main.css">

  <script>
    (function(){
      try {
        var s = localStorage.getItem('superray_theme');
        var d = s ? s === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches;
        document.documentElement.setAttribute('data-theme', d ? 'dark' : 'light');${autoLocaleMatchScript}
      } catch (e) {}
    })();
  </script>

  <script type="application/ld+json">
${buildJsonLd(localeMeta, t, pageKey, pageSlug, resolvedTitle, resolvedDesc)}
  </script>
</head>
<body>
  <a class="skip-link" href="#main-content">Skip to content</a>

  <header class="site-header">
    <div class="wrap">
      <div class="header-bar lg-pill">
        <a class="brand-link" href="${homeHref}" aria-label="SuperRay">
          <img class="brand-wordmark wordmark-light" src="/assets/logo-wordmark-light.svg" alt="SuperRay" width="126" height="27">
          <img class="brand-wordmark wordmark-dark" src="/assets/logo-wordmark-dark.svg" alt="SuperRay" width="126" height="27">
        </a>

        <nav class="primary-nav" aria-label="Primary pages">
          <span class="nav-glide-pill" aria-hidden="true"></span>
          ${renderNavLinks()}
        </nav>

        <div class="header-tools">
          <button class="tool-circle-btn" id="theme-toggle-btn" type="button" aria-label="${escapeHtml(t.nav.toggleTheme)}" title="${escapeHtml(t.nav.toggleTheme)}">
            <svg class="icon-moon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>
            <svg class="icon-sun" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41-1.41"/></svg>
          </button>

          <div class="lang-dropdown" id="lang-dropdown">
            <button class="lang-btn" id="lang-btn" type="button" aria-haspopup="true" aria-expanded="false">
              <img class="flag-img" src="/assets/flags/${localeMeta.flag}.png" alt="${escapeHtml(localeMeta.nativeName)}" width="20" height="13">
              <span class="lang-label-text">${escapeHtml(localeMeta.nativeName)}</span>
              ${SF_ICONS.chevronDown}
            </button>
            <div class="lang-popover" role="menu">
              ${langMenuRows}
            </div>
          </div>

          <a class="store-pill-btn" href="${APP_STORE_SEARCH_URL}" target="_blank" rel="noopener">
            ${SF_ICONS.apple}
            <span>App Store</span>
          </a>

          <button class="mobile-menu-btn" id="mobile-menu-btn" type="button" aria-label="Menu" aria-expanded="false">
            ${SF_ICONS.menu}
          </button>
        </div>
      </div>

      <nav class="mobile-drawer" id="mobile-drawer" aria-label="Mobile navigation">
        ${renderNavLinks()}
      </nav>
    </div>
  </header>

  <main id="main-content">
${mainHtml}
  </main>

  <footer class="site-footer">
    <div class="wrap">
      <div class="footer-compact-top">
        <div class="footer-brand-inline">
          <a class="brand-link" href="${homeHref}" aria-label="SuperRay">
            <img class="brand-wordmark wordmark-light" src="/assets/logo-wordmark-light.svg" alt="SuperRay" width="108" height="23" loading="lazy">
            <img class="brand-wordmark wordmark-dark" src="/assets/logo-wordmark-dark.svg" alt="SuperRay" width="108" height="23" loading="lazy">
          </a>
          <span class="footer-sep" aria-hidden="true">·</span>
          <a class="footer-mail-link" href="mailto:${SUPPORT_EMAIL}">${SUPPORT_EMAIL}</a>
        </div>

        <nav class="footer-inline-nav" aria-label="Footer navigation">
          <a href="${localeUrlPath(localeMeta.slug, '')}">${escapeHtml(t.pages.navHome)}</a>
          <a href="${localeUrlPath(localeMeta.slug, 'architecture')}">${escapeHtml(t.nav.architecture)}</a>
          <a href="${localeUrlPath(localeMeta.slug, 'routing')}">${escapeHtml(t.pages.navRouting)}</a>
          <a href="${localeUrlPath(localeMeta.slug, 'macos')}">${escapeHtml(t.nav.macosPro)}</a>
          <a href="${localeUrlPath(localeMeta.slug, 'privacy')}">${escapeHtml(t.pages.navPrivacy)}</a>
          <a href="${localeUrlPath(localeMeta.slug, 'download')}">${escapeHtml(t.pages.navDownload)}</a>
        </nav>
      </div>

      <div class="footer-compact-bottom">
        <p class="footer-short-note">${escapeHtml(t.footer.shortNotice)}</p>
        <p class="footer-legal-meta">
          © ${new Date().getFullYear()} ${escapeHtml(t.specs.techProviderLabel)}: ${TECH_PROVIDER_LEGAL} · SuperRay v${APP_VERSION} · <a href="/llms.txt" class="mono" style="text-decoration:underline;text-underline-offset:2px;">llms.txt</a>
        </p>
      </div>
    </div>
  </footer>

  <script src="/assets/app.js" defer></script>
</body>
</html>
`;
}
