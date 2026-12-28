import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { LOCALES_META, PAGE_ROUTES } from '../src/templates/shared.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const distDir = path.resolve(__dirname, '../dist');

const errors = [];
function assert(cond, msg) {
  if (!cond) errors.push(msg);
}

const requiredRootFiles = [
  'index.html',
  'architecture/index.html',
  'routing/index.html',
  'macos/index.html',
  'download/index.html',
  'privacy/index.html',
  'index.md',
  'architecture/index.md',
  'routing/index.md',
  'macos/index.md',
  'download/index.md',
  'privacy/index.md',
  '404.html',
  'sitemap.xml',
  'robots.txt',
  '.well-known/security.txt',
  'llms.txt',
  'llms-full.txt',
  'version.json',
  'api/v1/version.json',
  'manifest.webmanifest',
  'assets/main.css',
  'assets/app.js',
  'assets/og-cover.png',
  'assets/screenshots/ipad-connect-light.png',
  'assets/screenshots/ipad-connect-dark.png',
  'assets/screenshots/iphone-connected-light.png',
  'assets/screenshots/iphone-connected-dark.png',
  'assets/screenshots/iphone-nodes-light.png',
  'assets/screenshots/iphone-nodes-dark.png',
  'assets/screenshots/iphone-routing-light.png',
  'assets/screenshots/iphone-routing-dark.png',
  'assets/screenshots/iphone-create-light.png',
  'assets/screenshots/iphone-create-dark.png',
  'assets/screenshots/iphone-diagnosis-light.png',
  'assets/screenshots/iphone-diagnosis-dark.png',
  'assets/screenshots/wide-connect-light.png',
  'assets/screenshots/wide-connect-dark.png',
  'assets/screenshots/wide-routing-light.png',
  'assets/screenshots/wide-routing-dark.png',
  'assets/screenshots/brand-overview-board.png',
  'assets/screenshots/brand-overview-board-dark.png'
];

for (const rel of requiredRootFiles) {
  const full = path.join(distDir, rel);
  assert(fs.existsSync(full) && fs.statSync(full).size > 40, `Missing or empty artifact: dist/${rel}`);
}

let auditedPages = 0;
for (const loc of LOCALES_META) {
  const seenTitles = new Set();
  const seenDescs = new Set();

  for (const route of PAGE_ROUTES) {
    const prefix = loc.slug ? `${loc.slug}/` : '';
    const rel = route.slug ? `${prefix}${route.slug}/index.html` : `${prefix}index.html`;
    const full = path.join(distDir, rel);
    assert(fs.existsSync(full), `Missing localized route: dist/${rel}`);
    if (!fs.existsSync(full)) continue;

    auditedPages++;
    const html = fs.readFileSync(full, 'utf8');
    assert(html.includes(`lang="${loc.htmlLang}"`), `${rel}: missing lang="${loc.htmlLang}"`);
    assert(html.includes(`data-page="${route.key}"`), `${rel}: missing data-page="${route.key}"`);
    assert(html.includes('rel="canonical"'), `${rel}: missing canonical`);
    assert(html.includes('hreflang="x-default"'), `${rel}: missing hreflang x-default`);
    assert(html.includes('type="text/markdown"'), `${rel}: missing GEO markdown alternate link`);
    assert(html.includes('Dcom Group Limited'), `${rel}: missing Dcom Group Limited`);
    assert(html.includes('service@superray.net'), `${rel}: missing service@superray.net`);

    // Semantic single <h1> check
    const h1Count = (html.match(/<h1[\s>]/g) || []).length;
    assert(h1Count === 1, `${rel}: expected exactly 1 <h1>, found ${h1Count}`);

    // Unique per-page SEO title & meta description check
    const titleMatch = html.match(/<title>([\s\S]*?)<\/title>/);
    const descMatch = html.match(/<meta name="description" content="([^"]+)">/);
    assert(Boolean(titleMatch && titleMatch[1].length >= 24), `${rel}: title too short or missing`);
    assert(Boolean(descMatch && descMatch[1].length >= 60), `${rel}: meta description too short or missing`);
    if (titleMatch) {
      assert(!seenTitles.has(titleMatch[1]), `${rel}: duplicate <title> within locale ${loc.code}`);
      seenTitles.add(titleMatch[1]);
    }
    if (descMatch) {
      assert(!seenDescs.has(descMatch[1]), `${rel}: duplicate meta description within locale ${loc.code}`);
      seenDescs.add(descMatch[1]);
    }

    // Forbidden leaks & bloat checks
    assert(!html.includes('undefined') && !html.includes('[object Object]'), `${rel}: JS serialization leak`);
    assert(!html.includes('OneXray') && !html.includes('One Xray'), `${rel}: forbidden OneXray`);
    assert(!html.includes('Super Ray'), `${rel}: forbidden spaced "Super Ray"`);
    assert(!html.includes('运营公司') && !html.includes('營運公司'), `${rel}: forbidden "运营公司"`);
    assert(!html.includes('Partout') && !html.includes('GPL-3.0'), `${rel}: forbidden GPL-3.0 / Partout reference`);
    assert(!html.includes('Liquid Glass') && !html.includes('液态玻璃') && !html.includes('液態玻璃'), `${rel}: internal UI buzzword bloat should be omitted`);
    assert(!html.includes('148.135.'), `${rel}: forbidden real IP leaked in HTML`);
    assert(!html.includes('/assets/flags/tw.png'), `${rel}: Traditional Chinese must use Hong Kong SAR flag (hk.png)`);

    // JSON-LD schema integrity check
    const ldMatch = html.match(/<script type="application\/ld\+json">\s*([\s\S]*?)\s*<\/script>/);
    assert(Boolean(ldMatch), `${rel}: missing JSON-LD`);
    if (ldMatch) {
      try {
        const parsed = JSON.parse(ldMatch[1]);
        const types = new Set((parsed['@graph'] || []).map((n) => n['@type']));
        for (const reqType of ['Organization', 'WebSite', 'SoftwareApplication', 'BreadcrumbList', 'WebPage']) {
          assert(types.has(reqType), `${rel}: JSON-LD missing ${reqType}`);
        }
        if (route.key === 'architecture') assert(types.has('ItemList'), `${rel}: JSON-LD missing ItemList for 19 protocols`);
        if (route.key === 'download') {
          assert(types.has('HowTo'), `${rel}: JSON-LD missing HowTo`);
          assert(types.has('FAQPage'), `${rel}: JSON-LD missing FAQPage`);
        }
      } catch (err) {
        errors.push(`${rel}: invalid JSON-LD (${err.message})`);
      }
    }
  }
}

const sitemap = fs.readFileSync(path.join(distDir, 'sitemap.xml'), 'utf8');
assert((sitemap.match(/<url>/g) || []).length === 48, 'sitemap.xml must index all 48 localized pages');

const llmsTxt = fs.readFileSync(path.join(distDir, 'llms.txt'), 'utf8');
const llmsFull = fs.readFileSync(path.join(distDir, 'llms-full.txt'), 'utf8');
assert(llmsTxt.includes('index.md') && !llmsTxt.includes('Liquid Glass'), 'llms.txt must link Markdown mirrors and avoid internal buzzwords');
assert(llmsFull.includes('19 Supported Protocols') && !llmsFull.includes('GPL-3.0'), 'llms-full.txt must include full protocol matrix and 0-GPL');

if (errors.length > 0) {
  console.error('[SuperRay SEO/GEO & Multi-Page Verify] FAILED:\n - ' + errors.join('\n - '));
  process.exit(1);
}

console.log(`[SuperRay SEO/GEO & Multi-Page Verify] ALL CHECKS PASSED across ${auditedPages} pages (6 routes x 8 languages) + 6 GEO Markdown mirrors + JSON-LD + sitemap.xml + llms.txt.`);
