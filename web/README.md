# SuperRay Official Website (`superray.net`)

Standalone official web project for **SuperRay v1.0.0** — the native Apple network protocol visualization, connection, and IP split-routing client tool for `iPhone`, `iPhone Duo`, `iPad`, and `macOS`.

## Directory Structure
- `src/locales/` — 8 complete localized dictionaries (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `ru`, `es`, `fr`)
- `src/templates/` — Static HTML5 SSR/SSG page templates with localized Schema.org `@graph` JSON-LD & `hreflang` clusters
- `src/styles/main.css` — iOS 27 & macOS 27 Liquid Glass adaptive Light/Dark stylesheet (`#066ff0` unified brand blue)
- `public/` — Official vector logos (`Super ✦ Ray` wordmarks, shooting-ray mark), iOS 27 / macOS 27 icons, 3:2 country flags, `1200×630` Open Graph card, and progressive interactive runtime (`app.js`)
- `scripts/build.mjs` — Zero-dependency Node ESM Static Site Generator outputting pure static HTML + SEO (`sitemap.xml`, `robots.txt`) + GEO (`llms.txt`, `llms-full.txt`) + App Update Manifest (`version.json`, `api/v1/version.json`) into `dist/`
- `scripts/server.mjs` — Local static preview & live-watch development server
- `scripts/verify.mjs` — Automated SEO, GEO, JSON-LD, compliance, and localization integrity verifier

## Commands
```bash
npm run build     # Build production static site into dist/
npm run verify    # Audit all 16 localized HTML pages, JSON-LD, hreflang, SEO & GEO artifacts
npm run dev       # Build and start watch dev server on http://localhost:4321
npm run preview   # Serve production dist/ on http://localhost:4321
```

## Deployment
`dist/` is 100% static and ready to deploy directly to Cloudflare Pages, Vercel, Nginx, or GitHub Pages under `https://superray.net`.
