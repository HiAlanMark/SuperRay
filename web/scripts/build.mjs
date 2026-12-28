import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  SITE_ORIGIN,
  APP_VERSION,
  TECH_PROVIDER_LEGAL,
  SUPPORT_EMAIL,
  APP_STORE_SEARCH_URL,
  PAGE_ROUTES,
  LOCALES_META,
  localeUrlPath
} from '../src/templates/shared.mjs';

import {
  renderHomePage,
  renderArchitecturePage,
  renderRoutingPage,
  renderMacosPage,
  renderDownloadPage,
  renderPrivacyPage
} from '../src/templates/pages.mjs';

import en from '../src/locales/en.mjs';
import zhHans from '../src/locales/zh-Hans.mjs';
import zhHant from '../src/locales/zh-Hant.mjs';
import ja from '../src/locales/ja.mjs';
import ko from '../src/locales/ko.mjs';
import ru from '../src/locales/ru.mjs';
import es from '../src/locales/es.mjs';
import fr from '../src/locales/fr.mjs';

const LOCALE_DICTS = {
  en,
  'zh-Hans': zhHans,
  'zh-Hant': zhHant,
  ja,
  ko,
  ru,
  es,
  fr
};

const PAGE_RENDERERS = {
  home: renderHomePage,
  architecture: renderArchitecturePage,
  routing: renderRoutingPage,
  macos: renderMacosPage,
  download: renderDownloadPage,
  privacy: renderPrivacyPage
};

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');
const publicDir = path.join(rootDir, 'public');
const distDir = path.join(rootDir, 'dist');

function copyDirRecursive(src, dest) {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    if (entry.name === '.DS_Store') continue;
    const srcPath = path.join(src, entry.name);
    const destPath = path.join(dest, entry.name);
    if (entry.isDirectory()) copyDirRecursive(srcPath, destPath);
    else fs.copyFileSync(srcPath, destPath);
  }
}

function writeDistFile(relPath, content) {
  const fullPath = path.join(distDir, relPath);
  fs.mkdirSync(path.dirname(fullPath), { recursive: true });
  fs.writeFileSync(fullPath, content, 'utf8');
}

function buildSitemapXml() {
  const today = '2026-12-28';
  const urlBlocks = [];

  for (const route of PAGE_ROUTES) {
    const xhtmlAlternates = [
      `    <xhtml:link rel="alternate" hreflang="x-default" href="${SITE_ORIGIN}${localeUrlPath('', route.slug)}"/>`
    ];
    for (const loc of LOCALES_META) {
      const altHref = `${SITE_ORIGIN}${localeUrlPath(loc.slug, route.slug)}`;
      for (const hl of loc.hreflangs) {
        xhtmlAlternates.push(`    <xhtml:link rel="alternate" hreflang="${hl}" href="${altHref}"/>`);
      }
    }

    for (const loc of LOCALES_META) {
      const locHref = `${SITE_ORIGIN}${localeUrlPath(loc.slug, route.slug)}`;
      const priority = route.slug === '' ? (loc.slug === '' ? '1.0' : '0.95') : route.slug === 'privacy' ? '0.65' : '0.88';
      urlBlocks.push(`  <url>
    <loc>${locHref}</loc>
    <lastmod>${today}</lastmod>
    <changefreq>weekly</changefreq>
    <priority>${priority}</priority>
${xhtmlAlternates.join('\n')}
  </url>`);
    }
  }

  return `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"
        xmlns:xhtml="http://www.w3.org/1999/xhtml">
${urlBlocks.join('\n')}
</urlset>
`;
}

function buildRobotsTxt() {
  const crawlers = [
    '*',
    'Googlebot',
    'Bingbot',
    'Applebot',
    'Applebot-Extended',
    'Baiduspider',
    'Yandex',
    'NaverBot',
    'GPTBot',
    'OAI-SearchBot',
    'ChatGPT-User',
    'Google-Extended',
    'ClaudeBot',
    'Claude-SearchBot',
    'PerplexityBot',
    'DuckAssistBot',
    'YouBot'
  ];

  return `# SuperRay Official Website — Search (SEO) & Generative AI (GEO) Crawler Policy
${crawlers.map((bot) => `User-agent: ${bot}\nAllow: /\n`).join('\n')}
Sitemap: ${SITE_ORIGIN}/sitemap.xml
`;
}

function buildSecurityTxt() {
  return `Contact: mailto:${SUPPORT_EMAIL}
Canonical: ${SITE_ORIGIN}/.well-known/security.txt
Policy: ${SITE_ORIGIN}/privacy/
Preferred-Languages: en, zh, ja, ko, ru, es, fr
Expires: 2028-12-31T23:59:59.000Z
`;
}

function buildLlmsTxt() {
  return `# SuperRay

> SuperRay (v${APP_VERSION}) is a native multi-protocol network client and country IP split-routing tool for iPhone (iOS 17+), iPad (iPadOS 17+), and Mac (macOS 14+ Apple Silicon), engineered by Technology Provider ${TECH_PROVIDER_LEGAL}. SuperRay is strictly a pure local client software tool — it never operates, sells, or rents VPN servers or traffic relay lines, requires no user account, and executes 100% on-device with zero traffic logs.

## Canonical Pages & Machine-Readable Markdown Mirrors
- [Overview](${SITE_ORIGIN}/) ([Markdown](${SITE_ORIGIN}/index.md)): Multi-device overview, 4 core capabilities, and client tool summary
- [Protocols & Local Architecture](${SITE_ORIGIN}/architecture/) ([Markdown](${SITE_ORIGIN}/architecture/index.md)): 3-stage on-device data path, 19 supported protocols, one-step subscription parser, 4-mode load balancing, 4-stage connection diagnostics, and comparison vs. commercial VPN services
- [Country IP Split-Routing & Automation](${SITE_ORIGIN}/routing/) ([Markdown](${SITE_ORIGIN}/routing/index.md)): Multi-country GeoIP split-routing, Xray JSON / Clash YAML / Surge .list rule imports, Wi-Fi SSID / Cellular / Ethernet auto-switching, and iOS Control Center toggle
- [macOS Per-App VPN & Diagnostics](${SITE_ORIGIN}/macos/) ([Markdown](${SITE_ORIGIN}/macos/index.md)): macOS Per-App Global VPN (Darwin process socket router), Menu Bar live speed & quota monitor, HTTP/TLS capture, route tester, DNS check, and screen QR recognition
- [Privacy, Permissions & Open Source](${SITE_ORIGIN}/privacy/) ([Markdown](${SITE_ORIGIN}/privacy/index.md)): Zero-log privacy policy, Apple system permissions table, and permissive open-source component licenses
- [Download, Licensing & FAQ](${SITE_ORIGIN}/download/) ([Markdown](${SITE_ORIGIN}/download/index.md)): iPhone / iPad / Mac requirements, one-time App Store purchase (up to 10 personal devices), 3-step quick start, technical specs, and FAQ

## Complete Single-File Reference
- [Full Technical & Entity Reference](${SITE_ORIGIN}/llms-full.txt): Complete 19-protocol matrix, subscription/rule formats, system permissions, open-source licenses, comparison table, and Q&A

## Localized Editions (All 6 Pages Available in 8 Languages)
- [English (Default)](${SITE_ORIGIN}/)
- [简体中文](${SITE_ORIGIN}/zh-cn/)
- [繁體中文](${SITE_ORIGIN}/zh-tw/)
- [日本語](${SITE_ORIGIN}/ja/)
- [한국어](${SITE_ORIGIN}/ko/)
- [Русский](${SITE_ORIGIN}/ru/)
- [Español](${SITE_ORIGIN}/es/)
- [Français](${SITE_ORIGIN}/fr/)

## Core Entity Facts
- **Application Name**: SuperRay (strictly one word)
- **Current Version**: v${APP_VERSION}
- **Supported Platforms**: iPhone (iOS 17.0+), iPad (iPadOS 17.0+), Mac (macOS 14.0+ Apple Silicon)
- **Technology Provider**: ${TECH_PROVIDER_LEGAL}
- **Support Contact**: ${SUPPORT_EMAIL}
- **Distribution & Licensing**: Apple App Store, One-Time Purchase (up to 10 personal devices per Apple ID)
`;
}

function buildRouteMarkdownMirrors() {
  const ossRows = [
    ['Xray-core', 'MPL-2.0', 'https://github.com/XTLS/Xray-core', en.oss.items.xray],
    ['Tor', 'BSD-3-Clause', 'https://gitlab.torproject.org/tpo/core/tor', en.oss.items.tor],
    ['quic-go', 'MIT', 'https://github.com/quic-go/quic-go', en.oss.items.quicgo],
    ['uTLS & Go x/crypto', 'BSD-3-Clause', 'https://github.com/refraction-networking/utls', en.oss.items.utls],
    ['domain-list-community & geoip', 'MIT / CC-BY-SA-4.0', 'https://github.com/v2fly/domain-list-community', en.oss.items.geodata]
  ];

  return {
    'index.md': `# ${en.pageSeo.home.title}

Canonical URL: ${SITE_ORIGIN}/

${en.hero.lead}

> ${en.hero.toolFootnote}

## Key Capabilities
${en.seo.featureList.map((f) => `- ${f}`).join('\n')}

## Core Facts
- **Supported Protocols**: 19
- **Personal Devices per Apple ID**: Up to 10 (One-Time App Store Purchase)
- **Execution Model**: 100% On-Device, Zero Relay, Zero Traffic Logs
- **Technology Provider**: ${TECH_PROVIDER_LEGAL} (${SUPPORT_EMAIL})
`,

    'architecture/index.md': `# ${en.pageSeo.architecture.title}

Canonical URL: ${SITE_ORIGIN}/architecture/

${en.arch.subtitle}

## 3-Stage Local Data Path
1. **${en.arch.step1Title}**: ${en.arch.step1Body}
2. **${en.arch.step2Title}**: ${en.arch.step2Body}
3. **${en.arch.step3Title}**: ${en.arch.step3Body}

> **${en.arch.zeroTitle}** ${en.arch.zeroBody}

## Workflow Capabilities
${en.arch.workflow.cards.map((c, i) => `${i + 1}. **${c.title}** (${c.tags}): ${c.desc}`).join('\n')}

## 19 Supported Protocols
${en.protocols.groups.map((g) => `### ${g.title}\n${g.desc}\n- ${g.items.join('\n- ')}`).join('\n\n')}

## ${en.arch.compareHeading}
| ${en.arch.tableHeaders.join(' | ')} |
| :--- | :--- | :--- |
${en.arch.tableRows.map((r) => `| ${r.join(' | ')} |`).join('\n')}
`,

    'routing/index.md': `# ${en.pageSeo.routing.title}

Canonical URL: ${SITE_ORIGIN}/routing/

${en.bento.cards[1].body}

## Split-Routing & Rule-Set Compatibility
- **Country / Region GeoIP Split**: Optional local IP region suggestion (never force-selected), bypass selected countries or tunnel selected countries only.
- **Compatible Rule Formats**: Xray Routing JSON, Clash YAML (\`rules\` and \`rule-providers\`), Surge \`.list\` / \`.conf\`, and \`superray://routing\` quick links.
- **Local Network & Ad Filtering**: One-tap Local LAN bypass (\`192.168.0.0/16\`, AirDrop, NAS) and offline GeoSite ad/tracker domain blocking.

## Automatic Network Scene Switching
${en.bento.cards[2].body}
- Per-SSID Wi-Fi rules (assign dedicated node, load balancer pool, or direct standby)
- Cellular (5G / LTE) and macOS Wired Ethernet policies
- 1-tap iOS Control Center toggle without opening the app
`,

    'macos/index.md': `# ${en.pageSeo.macos.title}

Canonical URL: ${SITE_ORIGIN}/macos/

${en.bento.cards[0].body}

## macOS Desktop Capabilities
- **Per-App Global VPN**: Matches local process sockets via Darwin \`libproc\` so only selected macOS applications (and child helper processes) use \`utun\` tunnel while other apps stay direct.
- **Menu Bar Monitor**: Resident live uplink/downlink throughput, monthly traffic quota pool tracking, and instant routing mode switching (\`< 0.5%\` idle CPU).
- **HTTP / TLS Capture**: ${en.pages.macToolCaptureDesc}
- **Route Tester**: ${en.pages.macToolSandboxDesc}
- **DNS Check**: ${en.pages.macToolDnsDesc}
- **Screen QR Recognition**: ${en.pages.macToolQrDesc}
`,

    'privacy/index.md': `# ${en.pageSeo.privacy.title}

Canonical URL: ${SITE_ORIGIN}/privacy/

${en.pages.transparencyCardBody}

## Apple System Permissions Disclosure
| Permission | Scope | On-Device Purpose |
| :--- | :--- | :--- |
${en.pages.permissionsList.map((p) => `| ${p.name} | ${p.scope} | ${p.desc} |`).join('\n')}

## Open-Source Components & Licenses
| Component | License | Upstream | Role in SuperRay |
| :--- | :--- | :--- | :--- |
${ossRows.map((r) => `| ${r[0]} | ${r[1]} | ${r[2]} | ${r[3]} |`).join('\n')}

## ${en.privacy.title} (${en.privacy.updatedLabel})
${en.privacy.sections.map((s) => `### ${s.h}\n${s.p}`).join('\n\n')}
`,

    'download/index.md': `# ${en.pageSeo.download.title}

Canonical URL: ${SITE_ORIGIN}/download/
App Store: ${APP_STORE_SEARCH_URL}

${en.dl.subtitle}

## Supported Apple Platforms
${en.dl.platforms.map((p) => `- **${p.name}** (${p.req}): ${p.desc}`).join('\n')}

## One-Time Licensing Rules
${en.dl.rules.map((r, i) => `${i + 1}. **${r.title}**: ${r.desc}`).join('\n')}

## ${en.dl.stepsHeading}
${en.dl.steps.map((s, i) => `${i + 1}. **${s.title}**: ${s.desc}`).join('\n')}

## Technical Specifications
- **Application**: SuperRay v${APP_VERSION}
- **Platforms**: iPhone (iOS 17.0+), iPad (iPadOS 17.0+), Mac (macOS 14.0+ Apple Silicon)
- **Subscription Formats**: URI / Base64, Clash / Mihomo YAML, sing-box JSON, OpenVPN (.ovpn), WireGuard (.conf), .superray
- **Routing Rule Formats**: Xray JSON, Clash YAML, Surge .list
- **Interface Languages**: English (default), Simplified Chinese, Traditional Chinese, Japanese, Korean, Russian, Spanish, French
- **Technology Provider**: ${TECH_PROVIDER_LEGAL} (${SUPPORT_EMAIL})

## Frequently Asked Questions
${en.faq.items.map((f, i) => `### Q${i + 1}: ${f.q}\n${f.a}`).join('\n\n')}
`
  };
}

function buildLlmsFullTxt(mdMirrors) {
  return `${buildLlmsTxt()}

---

${Object.values(mdMirrors).join('\n---\n\n')}
`;
}

function buildVersionManifestJson() {
  return JSON.stringify(
    {
      appName: 'SuperRay',
      version: APP_VERSION,
      latestVersion: APP_VERSION,
      releaseDate: '2026-12-28',
      technologyProvider: TECH_PROVIDER_LEGAL,
      appStoreURL: APP_STORE_SEARCH_URL,
      iosDownloadURL: APP_STORE_SEARCH_URL,
      macDownloadURL: APP_STORE_SEARCH_URL,
      notes: {
        en: 'SuperRay v1.0.0 release for iPhone, iPad, and Mac: 19 protocols, one-step Clash/sing-box/Base64 subscription setup, macOS Per-App Global VPN, 4-mode load balancing, and Xray/Clash split-routing.',
        'zh-Hans': 'SuperRay v1.0.0 正式发布（iPhone · iPad · Mac）：支持 19 种协议、Clash/sing-box/Base64 订阅一键自动配置、macOS 指定应用全局 VPN、四模式负载均衡与 Xray/Clash 分流规则。',
        'zh-Hant': 'SuperRay v1.0.0 正式發佈（iPhone · iPad · Mac）：支援 19 種協議、Clash/sing-box/Base64 訂閱一鍵自動設定、macOS 指定應用全域 VPN、四模式負載均衡與 Xray/Clash 分流規則。',
        ja: 'SuperRay v1.0.0 リリース（iPhone・iPad・Mac）：19プロトコル、Clash/sing-box/Base64 サブスク自動設定、macOS 指定アプリ別VPN、4モード負荷分散、Xray/Clash 分流ルール対応。',
        ko: 'SuperRay v1.0.0 출시 (iPhone · iPad · Mac): 19종 프로토콜, Clash/sing-box/Base64 구독 자동 설정, macOS 앱별 글로벌 VPN, 4모드 로드 밸런싱 및 Xray/Clash 규칙 지원.',
        ru: 'Релиз SuperRay v1.0.0 для iPhone, iPad и Mac: 19 протоколов, автонастройка подписок Clash/sing-box/Base64, Per-App VPN на macOS и правила Xray/Clash.',
        es: 'Lanzamiento de SuperRay v1.0.0 para iPhone, iPad y Mac: 19 protocolos, suscripciones automáticas Clash/sing-box/Base64, VPN por App en macOS y reglas Xray/Clash.',
        fr: 'Sortie de SuperRay v1.0.0 pour iPhone, iPad et Mac : 19 protocoles, abonnements auto-configurés Clash/sing-box/Base64, VPN par App sur macOS et règles Xray/Clash.'
      }
    },
    null,
    2
  );
}

const startedAt = Date.now();
fs.rmSync(distDir, { recursive: true, force: true });
fs.mkdirSync(distDir, { recursive: true });

copyDirRecursive(publicDir, distDir);
fs.copyFileSync(path.join(rootDir, 'src/styles/main.css'), path.join(distDir, 'assets/main.css'));

let pageCount = 0;
for (const localeMeta of LOCALES_META) {
  const dict = LOCALE_DICTS[localeMeta.code];
  for (const route of PAGE_ROUTES) {
    const renderer = PAGE_RENDERERS[route.key];
    const prefix = localeMeta.slug ? `${localeMeta.slug}/` : '';
    const relOut = route.slug ? `${prefix}${route.slug}/index.html` : `${prefix}index.html`;
    writeDistFile(relOut, renderer(localeMeta, dict));
    pageCount++;
  }
}

const mdMirrors = buildRouteMarkdownMirrors();
for (const [relMd, mdContent] of Object.entries(mdMirrors)) {
  writeDistFile(relMd, mdContent);
}

writeDistFile(
  '404.html',
  `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>404 — SuperRay</title><meta name="robots" content="noindex"><link rel="stylesheet" href="/assets/main.css"></head><body><main class="wrap" style="min-height:85vh;display:flex;align-items:center;justify-content:center;text-align:center;"><div class="sr-surface-group" style="max-width:440px;padding:32px;"><h1 style="margin:0 0 10px;">404</h1><p style="margin:0 0 20px;color:var(--ink-2);">Page not found on superray.net.</p><a class="btn-brand" href="/">SuperRay Home</a></div></main></body></html>`
);
writeDistFile('sitemap.xml', buildSitemapXml());
writeDistFile('robots.txt', buildRobotsTxt());
writeDistFile('.well-known/security.txt', buildSecurityTxt());
writeDistFile('llms.txt', buildLlmsTxt());
writeDistFile('llms-full.txt', buildLlmsFullTxt(mdMirrors));
const verJson = buildVersionManifestJson();
writeDistFile('version.json', verJson);
writeDistFile('api/v1/version.json', verJson);
writeDistFile(
  'manifest.webmanifest',
  JSON.stringify(
    {
      name: 'SuperRay',
      short_name: 'SuperRay',
      description: en.pageSeo.home.description,
      start_url: '/',
      display: 'standalone',
      background_color: '#f5f6f9',
      theme_color: '#066ff0',
      icons: [
        { src: '/assets/icons/icon-192.png', sizes: '192x192', type: 'image/png' },
        { src: '/assets/icons/icon-512.png', sizes: '512x512', type: 'image/png' }
      ]
    },
    null,
    2
  )
);

console.log(`[SuperRay SSG] Built ${pageCount} localized HTML pages + 6 GEO Markdown mirrors + SEO/GEO manifests in ${Date.now() - startedAt}ms.`);
