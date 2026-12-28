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
  '404.html',
  'sitemap.xml',
  'robots.txt',
  'llms.txt',
  'llms-full.txt',
  'version.json',
  'api/v1/version.json',
  'manifest.webmanifest',
  'assets/main.css',
  'assets/app.js',
  'assets/og-cover.png',
  'assets/icons/ios27/ray-light.png',
  'assets/icons/ios27/ray-dark.png',
  'assets/icons/ios27/ray-clear-light.png',
  'assets/icons/ios27/blue-light.png',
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
  'assets/screenshots/ios27-appearances-board.png',
  'assets/screenshots/brand-overview-board.png',
  'assets/screenshots/brand-overview-board-dark.png'
];

for (const rel of requiredRootFiles) {
  assert(fs.existsSync(path.join(distDir, rel)), `Missing artifact: dist/${rel}`);
}

let auditedPages = 0;
for (const loc of LOCALES_META) {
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
    assert(html.includes('Dcom Group Limited'), `${rel}: missing Dcom Group Limited`);
    assert(html.includes('service@superray.net'), `${rel}: missing service@superray.net`);
    assert(!html.includes('undefined'), `${rel}: literal "undefined" leaked into HTML`);
    assert(!html.includes('OneXray') && !html.includes('One Xray'), `${rel}: forbidden OneXray`);
    assert(!html.includes('Partout') && !html.includes('GPL-3.0'), `${rel}: forbidden GPL-3.0 / Partout reference`);
    assert(!html.includes('Super Ray'), `${rel}: forbidden spaced "Super Ray"`);
    assert(!html.includes('运营公司') && !html.includes('營運公司'), `${rel}: forbidden "运营公司"`);
    assert(!html.includes('148.135.'), `${rel}: forbidden real IP leaked in HTML`);
    assert(!html.includes('/assets/flags/tw.png'), `${rel}: Traditional Chinese must use Hong Kong SAR flag (hk.png)`);

    const ldMatch = html.match(/<script type="application\/ld\+json">\s*([\s\S]*?)\s*<\/script>/);
    assert(Boolean(ldMatch), `${rel}: missing JSON-LD`);
    if (ldMatch) {
      try {
        JSON.parse(ldMatch[1]);
      } catch (err) {
        errors.push(`${rel}: invalid JSON-LD (${err.message})`);
      }
    }
  }
}

const sitemap = fs.readFileSync(path.join(distDir, 'sitemap.xml'), 'utf8');
assert((sitemap.match(/<url>/g) || []).length === 48, 'sitemap.xml must index all 48 localized pages');

if (errors.length > 0) {
  console.error('[SuperRay Multi-Page Verify] FAILED:\n - ' + errors.join('\n - '));
  process.exit(1);
}

console.log(`[SuperRay Multi-Page Verify] ALL CHECKS PASSED across ${auditedPages} pre-rendered pages (6 dedicated routes x 8 languages) + sitemap.xml + llms.txt.`);
