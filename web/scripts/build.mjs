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
  const today = '2026-12-27';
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
      const priority = route.slug === '' ? (loc.slug === '' ? '1.0' : '0.95') : route.slug === 'privacy' ? '0.6' : '0.85';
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
    'DuckAssistBot'
  ];

  return `# SuperRay Official Website — Search & Generative AI (GEO) Crawler Policy
${crawlers.map((bot) => `User-agent: ${bot}\nAllow: /\n`).join('\n')}
Sitemap: ${SITE_ORIGIN}/sitemap.xml
`;
}

function buildLlmsTxt() {
  return `# SuperRay

> SuperRay (v${APP_VERSION}) is a native Apple network protocol visualization, connection management, universal subscription auto-configuration, and precision IP split-routing client tool for iPhone, iPhone Duo, iPad, and macOS. Built with iOS 27 and macOS 27 Liquid Glass design by Technology Provider ${TECH_PROVIDER_LEGAL}. SuperRay is strictly a pure local client software tool — it never sells, operates, or provides VPN servers, proxy nodes, or traffic relay services, and executes 100% on-device with zero user logs.

## Dedicated Site Architecture (English Default)
- [Overview](${SITE_ORIGIN}/): Native Apple Liquid Glass Connect dashboard, multi-device Retina showcase, and pure client tool overview
- [Protocols & Architecture](${SITE_ORIGIN}/architecture/): 3-stage local execution data-path pipeline, one-step universal subscription auto-setup (Base64 / mixed URIs, Clash & Mihomo YAML, sing-box JSON, OpenVPN .ovpn, WireGuard .conf, .superray with Profile-Title & Subscription-Userinfo traffic quota sync), 4-mode Load Balancer, 4-stage fault diagnosis, 19 supported protocols, and comparison vs. commercial VPN services
- [Split-Routing & Scene Automation](${SITE_ORIGIN}/routing/): Interactive multi-country GeoIP split-routing (RFC 5737 test IP preview), Xray JSON / Clash YAML / Surge .list rule imports, Control Center 1-tap silent toggle, and Wi-Fi SSID / Cellular / Ethernet scene automation
- [macOS Desktop Pro](${SITE_ORIGIN}/macos/): macOS Per-App Global VPN (Darwin process tree socket router), Menu Bar resident live speed & quota monitor, Packet Capture, Route Sandbox, DNS pollution check, and Screen QR scanner
- [Privacy, System Permissions & Open Source](${SITE_ORIGIN}/privacy/): System permissions public disclosure matrix, 0-GPL open-source protocol engines & licenses (Xray-core MPL-2.0, Tor BSD-3-Clause, quic-go MIT, uTLS & Go x/crypto BSD-3-Clause, GeoIP/GeoSite MIT/CC-BY-SA-4.0), and zero-log Privacy Policy
- [Download, Licensing & FAQ](${SITE_ORIGIN}/download/): iPhone & iPhone Duo, iPad, and Mac platform requirements, one-time App Store purchase rules (up to 10 personal devices via silent StoreKit 2 verification), 3-step quick start, technical specifications, and FAQ

## Multilingual Editions (Each With All 6 Dedicated Pages)
- [English](${SITE_ORIGIN}/)
- [简体中文](${SITE_ORIGIN}/zh-cn/)
- [繁體中文](${SITE_ORIGIN}/zh-tw/)
- [日本語](${SITE_ORIGIN}/ja/)
- [한국어](${SITE_ORIGIN}/ko/)
- [Русский](${SITE_ORIGIN}/ru/)
- [Español](${SITE_ORIGIN}/es/)
- [Français](${SITE_ORIGIN}/fr/)

## Core Entity Facts
- **Application Name**: SuperRay (strictly one word)
- **Version**: v${APP_VERSION}
- **Technology Provider**: ${TECH_PROVIDER_LEGAL}
- **Support Email**: ${SUPPORT_EMAIL}
- **Complete Technical Reference**: ${SITE_ORIGIN}/llms-full.txt
`;
}

function buildLlmsFullTxt() {
  return `${buildLlmsTxt()}

---

## Architectural Distinction: SuperRay Client Tool vs. Commercial VPN Providers

| Dimension | SuperRay (Native Client Tool) | Commercial VPN Services |
| :--- | :--- | :--- |
| Primary Function | Local protocol visualization, connection & split-routing software | Bundled server rental & traffic transit subscription |
| Endpoint Source | 100% user-configured (self-hosted VPS, corporate gateway, universal subscription URL [Base64, Clash/Mihomo YAML, sing-box JSON, .ovpn, .conf], or URI/QR) | Vendor-operated closed server network |
| Protocol Matrix | 19 protocols + 4-mode Load Balancer + Multi-Hop chains | Typically 1–2 vendor-locked protocols |
| macOS Per-App Control | Native Per-App Global VPN tracking chosen apps & child helper processes | System-wide tunnel toggle |
| Split-Routing Ecosystem | Visual multi-country IP split + Xray JSON + Clash YAML + Surge .list | Minimal or none |
| Data & Privacy Path | 100% on-device; 0 bytes transit ${TECH_PROVIDER_LEGAL}; 0 logs | All traffic transits vendor servers |
| Licensing | One-time App Store tool purchase (up to 10 personal devices) | Recurring monthly/annual subscription |

## Authoritative FAQ
${en.faq.items.map((f, i) => `### Q${i + 1}: ${f.q}\n${f.a}`).join('\n\n')}
`;
}

function buildVersionManifestJson() {
  return JSON.stringify(
    {
      appName: 'SuperRay',
      version: APP_VERSION,
      latestVersion: APP_VERSION,
      releaseDate: '2026-12-27',
      technologyProvider: TECH_PROVIDER_LEGAL,
      appStoreURL: APP_STORE_SEARCH_URL,
      iosDownloadURL: APP_STORE_SEARCH_URL,
      macDownloadURL: APP_STORE_SEARCH_URL,
      notes: {
        en: 'SuperRay v1.0.0 official release featuring iOS 27 & macOS 27 Liquid Glass UI, 19 protocols, one-step universal subscription auto-setup (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), macOS Per-App Global VPN, 4-mode Load Balancer, and Clash/Xray split-routing rules.',
        'zh-Hans': 'SuperRay v1.0.0 正式发布：原生 iOS 27 / macOS 27 液态玻璃界面，支持 19 种协议、全格式订阅一键自动配置（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS 指定应用全局 VPN、四模式负载均衡及 Clash / Xray 分流规则导入。',
        'zh-Hant': 'SuperRay v1.0.0 正式發佈：原生 iOS 27 / macOS 27 液態玻璃介面，支援 19 種協議、全格式訂閱一鍵自動設定（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS 指定應用全域 VPN、四模式負載均衡及 Clash / Xray 分流規則匯入。',
        ja: 'SuperRay v1.0.0 正式リリース：iOS 27 / macOS 27 Liquid Glass UI、19プロトコル、全形式サブスク自動構成（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS 指定アプリ別グローバルVPN、Clash / Xray ルール取込対応。',
        ko: 'SuperRay v1.0.0 정식 출시: iOS 27 / macOS 27 Liquid Glass UI, 19종 프로토콜, 통합 구독 자동 설정(Base64, Clash YAML, sing-box JSON, .ovpn, .conf), macOS 지정 앱 글로벌 VPN 및 Clash / Xray 규칙 가져오기 지원.',
        ru: 'Официальный релиз SuperRay v1.0.0: интерфейс Liquid Glass, 19 протоколов, автонастройка универсальных подписок (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), Per-App Global VPN на macOS и импорт правил Clash / Xray.',
        es: 'Lanzamiento oficial de SuperRay v1.0.0 con interfaz Liquid Glass, 19 protocolos, autoconfiguración universal de suscripciones (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), VPN Global por App en macOS e importación Clash / Xray.',
        fr: 'Sortie officielle de SuperRay v1.0.0 : interface Liquid Glass, 19 protocoles, auto-configuration universelle d’abonnements (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), VPN Global par Application sur macOS et import Clash / Xray.'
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

writeDistFile(
  '404.html',
  `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>404 — SuperRay</title><link rel="stylesheet" href="/assets/main.css"></head><body><main class="wrap" style="min-height:85vh;display:flex;align-items:center;justify-content:center;text-align:center;"><div class="sr-surface-group" style="max-width:440px;padding:32px;"><h1 style="margin:0 0 10px;">404</h1><p style="margin:0 0 20px;color:var(--ink-2);">Page not found on superray.net.</p><a class="btn-brand" href="/">SuperRay Home</a></div></main></body></html>`
);
writeDistFile('sitemap.xml', buildSitemapXml());
writeDistFile('robots.txt', buildRobotsTxt());
writeDistFile('llms.txt', buildLlmsTxt());
writeDistFile('llms-full.txt', buildLlmsFullTxt());
const verJson = buildVersionManifestJson();
writeDistFile('version.json', verJson);
writeDistFile('api/v1/version.json', verJson);
writeDistFile(
  'manifest.webmanifest',
  JSON.stringify(
    {
      name: 'SuperRay',
      short_name: 'SuperRay',
      start_url: '/',
      display: 'standalone',
      background_color: '#f6f7f9',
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

console.log(`[SuperRay SSG] Built ${pageCount} dedicated multi-page localized static HTML pages + SEO/GEO manifests in ${Date.now() - startedAt}ms.`);
