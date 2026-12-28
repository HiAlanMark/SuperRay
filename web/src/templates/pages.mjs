import {
  APP_VERSION,
  TECH_PROVIDER_LEGAL,
  SUPPORT_EMAIL,
  APP_STORE_SEARCH_URL,
  SF_ICONS,
  localeUrlPath,
  escapeHtml,
  renderDocumentShell
} from './shared.mjs';

/* ==========================================================================
   PAGE 1: / — MASTER EDITORIAL HOMEPAGE (Uncropped Studio Stage + 12-Col Bento)
   ========================================================================== */
export function renderHomePage(localeMeta, t) {
  const archHref = localeUrlPath(localeMeta.slug, 'architecture');
  const routingHref = localeUrlPath(localeMeta.slug, 'routing');
  const macosHref = localeUrlPath(localeMeta.slug, 'macos');
  const privacyHref = localeUrlPath(localeMeta.slug, 'privacy');
  const downloadHref = localeUrlPath(localeMeta.slug, 'download');

  const mainHtml = `
    <section class="home-hero studio-grid-stage">
      <div class="wrap">
        <div class="home-hero-layout">
          <div>
            <div class="version-capsule">
              <span class="version-dot" aria-hidden="true"></span>
              <span>SuperRay v${APP_VERSION}</span>
              <span style="opacity:0.4;">·</span>
              <span class="mono" style="font-size:11.3px;">${escapeHtml(t.hero.platformsPill)}</span>
            </div>

            <h1 class="display-h1"><span class="h1-break">${escapeHtml(t.hero.titleLead)}</span><span class="h1-break">${escapeHtml(t.hero.titleHighlight)}</span></h1>

            <p class="lead-prose">${escapeHtml(t.hero.lead)}</p>

            <div class="hero-actions">
              <a class="btn-brand" href="${APP_STORE_SEARCH_URL}" target="_blank" rel="noopener">
                ${SF_ICONS.apple}
                <span>${escapeHtml(t.hero.primaryCta)}</span>
              </a>
              <a class="btn-quiet" href="${archHref}">
                <span>${escapeHtml(t.hero.secondaryCta)}</span>
                <span aria-hidden="true">→</span>
              </a>
            </div>

            <div class="hero-trust-pills">
              <span class="trust-chip"><span class="trust-chip-dot"></span>${escapeHtml(t.hero.trust1)}</span>
              <span class="trust-chip"><span class="trust-chip-dot"></span>${escapeHtml(t.hero.trust2)}</span>
              <span class="trust-chip"><span class="trust-chip-dot"></span>${escapeHtml(t.hero.trust3)}</span>
            </div>

            <div class="hero-tool-callout">
              <span class="hero-tool-callout-icon" aria-hidden="true">${SF_ICONS.shield}</span>
              <div><strong>${escapeHtml(t.hero.toolNoticeTitle)}</strong>${escapeHtml(t.hero.toolNoticeBody)}</div>
            </div>
          </div>

          <!-- Uncropped Full-Height iPad Pro 11" Connected Aurora + Overlapping Titanium iPhone 18 Pro -->
          <div class="keynote-hardware-stage" data-shot-switcher>
            <div class="keynote-duo-composition">
              <div class="keynote-ipad-back bezel-ipad">
                <img class="shot-light" src="/assets/screenshots/ipad-connect-light.png" alt="SuperRay iPadOS 27 Connected" width="1103" height="1600">
                <img class="shot-dark" src="/assets/screenshots/ipad-connect-dark.png" alt="SuperRay iPadOS 27 Dark Connected" width="1103" height="1600">
              </div>

              <div class="keynote-iphone-front bezel-iphone">
                <div class="shot-stack">
                  <div class="shot-pane is-active" data-shot-pane="connect">
                    <img class="shot-light" src="/assets/screenshots/iphone-connected-light.png" alt="SuperRay Connect" width="540" height="1172">
                    <img class="shot-dark" src="/assets/screenshots/iphone-connected-dark.png" alt="SuperRay Connect Dark" width="540" height="1172">
                  </div>
                  <div class="shot-pane" data-shot-pane="nodes">
                    <img class="shot-light" src="/assets/screenshots/iphone-nodes-light.png" alt="SuperRay Nodes" width="540" height="1172" loading="lazy">
                    <img class="shot-dark" src="/assets/screenshots/iphone-nodes-dark.png" alt="SuperRay Nodes Dark" width="540" height="1172" loading="lazy">
                  </div>
                  <div class="shot-pane" data-shot-pane="routing">
                    <img class="shot-light" src="/assets/screenshots/iphone-routing-light.png" alt="SuperRay Routing" width="540" height="1172" loading="lazy">
                    <img class="shot-dark" src="/assets/screenshots/iphone-routing-dark.png" alt="SuperRay Routing Dark" width="540" height="1172" loading="lazy">
                  </div>
                  <div class="shot-pane" data-shot-pane="create">
                    <img class="shot-light" src="/assets/screenshots/iphone-create-light.png" alt="SuperRay Create Node" width="540" height="1172" loading="lazy">
                    <img class="shot-dark" src="/assets/screenshots/iphone-create-dark.png" alt="SuperRay Create Node Dark" width="540" height="1172" loading="lazy">
                  </div>
                </div>
              </div>
            </div>

            <div class="floating-stage-dock lg-pill" role="tablist" aria-label="Screen preview">
              <button class="stage-dock-btn is-active" type="button" data-shot-target="connect">${escapeHtml(t.stage.tabConnect)}</button>
              <button class="stage-dock-btn" type="button" data-shot-target="nodes">${escapeHtml(t.stage.tabNodes)}</button>
              <button class="stage-dock-btn" type="button" data-shot-target="routing">${escapeHtml(t.stage.tabRouting)}</button>
              <button class="stage-dock-btn" type="button" data-shot-target="create">VLESS / 19+</button>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- ==================== ASYMMETRIC 12-COLUMN MASTER BENTO SHOWCASE ==================== -->
    <section class="editorial-band alt">
      <div class="wrap">
        <div class="section-header-bar" data-reveal>
          <div style="max-width:740px;">
            <h2 class="display-h2">${escapeHtml(t.bento.title)}</h2>
            <p class="lead-prose">${escapeHtml(t.bento.subtitle)}</p>
          </div>
        </div>

        <div class="master-bento-grid">
          <!-- Card A (7 cols): Smart Multi-Country IP Split-Routing -->
          <article class="bento-card bento-span-7 spotlight-card" data-reveal>
            <div>
              <div class="bento-card-top">
                <span class="sr-icon-well tinted">${SF_ICONS.routingTab}</span>
                <a class="chapter-link" href="${routingHref}">
                  <span>${escapeHtml(t.pages.navRouting)}</span>
                  <span aria-hidden="true">→</span>
                </a>
              </div>
              <h3 style="margin-top:14px;">${escapeHtml(t.bento.cards[1].title)}</h3>
              <p>${escapeHtml(t.bento.cards[1].body)}</p>
            </div>

            <div class="bento-visual-well crop-shot">
              <div class="bezel-board">
                <img class="shot-light" src="/assets/screenshots/wide-routing-light.png" alt="SuperRay Split-Routing" width="1500" height="1290" loading="lazy">
                <img class="shot-dark" src="/assets/screenshots/wide-routing-dark.png" alt="SuperRay Split-Routing Dark" width="1500" height="1290" loading="lazy">
              </div>
            </div>
          </article>

          <!-- Card B (5 cols): 19 Protocols & One-Step Universal Subscriptions -->
          <article class="bento-card bento-span-5 spotlight-card" data-reveal style="--reveal-delay:60ms;">
            <div>
              <div class="bento-card-top">
                <span class="sr-icon-well tinted">${SF_ICONS.server}</span>
                <a class="chapter-link" href="${archHref}">
                  <span>${escapeHtml(t.nav.architecture)}</span>
                  <span aria-hidden="true">→</span>
                </a>
              </div>
              <h3 style="margin-top:14px;">${escapeHtml(t.protocols.title)}</h3>
              <p>${escapeHtml(t.protocols.subtitle)}</p>
            </div>

            <div class="bento-visual-well">
              <div class="mini-sub-pipeline">
                <div class="mini-sub-formats">
                  <span class="mini-format-pill">Clash / Mihomo YAML</span>
                  <span class="mini-format-pill">sing-box JSON</span>
                  <span class="mini-format-pill">URI / Base64</span>
                  <span class="mini-format-pill">.ovpn · .conf</span>
                </div>
                <div class="mini-sub-sync-bar">
                  <span>Profile-Title + Quota Sync</span>
                  <span>Auto ✓</span>
                </div>
                <div class="mini-proto-matrix">
                  <span class="mini-proto-tag">VLESS REALITY</span>
                  <span class="mini-proto-tag">Hysteria2</span>
                  <span class="mini-proto-tag">TUIC v5</span>
                  <span class="mini-proto-tag">MASQUE</span>
                  <span class="mini-proto-tag">WireGuard</span>
                  <span class="mini-proto-tag">AnyTLS</span>
                  <span class="mini-proto-tag">ShadowTLS v3</span>
                  <span class="mini-proto-tag">IKEv2 / IPsec</span>
                  <span class="mini-proto-tag">Tor .onion</span>
                </div>
              </div>
            </div>
          </article>

          <!-- Card C (5 cols): 4-Mode Load Balancer & Network Scene Automation -->
          <article class="bento-card bento-span-5 spotlight-card" data-reveal>
            <div>
              <div class="bento-card-top">
                <span class="sr-icon-well tinted">${SF_ICONS.globe}</span>
                <a class="chapter-link" href="${routingHref}">
                  <span>${escapeHtml(t.stage.toolBalancer)}</span>
                  <span aria-hidden="true">→</span>
                </a>
              </div>
              <h3 style="margin-top:14px;">${escapeHtml(t.bento.cards[2].title)}</h3>
              <p>${escapeHtml(t.bento.cards[3].body)}</p>
            </div>

            <div class="bento-visual-well">
              <div class="mini-balancer-stack">
                <div class="mini-lb-header">
                  <span>Asia Least-Ping Pool</span>
                  <span>HTTP 204 · Active</span>
                </div>
                <div class="mini-lb-node">
                  <span>Tokyo Edge · VLESS</span>
                  <span class="mini-lb-ping">36 ms</span>
                </div>
                <div class="mini-lb-node">
                  <span>Singapore · Hysteria2</span>
                  <span class="mini-lb-ping">41 ms</span>
                </div>
                <div class="mini-lb-node">
                  <span>Wi-Fi SSID / Cellular / Control Center</span>
                  <span class="mono" style="font-size:11px;color:var(--accent);">Auto ✦</span>
                </div>
              </div>
            </div>
          </article>

          <!-- Card D (7 cols): macOS Per-App Global VPN & Desktop Suite -->
          <article class="bento-card bento-span-7 spotlight-card" data-reveal style="--reveal-delay:60ms;">
            <div>
              <div class="bento-card-top">
                <span class="sr-icon-well tinted">${SF_ICONS.mac}</span>
                <a class="chapter-link" href="${macosHref}">
                  <span>${escapeHtml(t.nav.macosPro)}</span>
                  <span aria-hidden="true">→</span>
                </a>
              </div>
              <h3 style="margin-top:14px;">${escapeHtml(t.bento.cards[0].title)}</h3>
              <p>${escapeHtml(t.bento.cards[0].body)}</p>
            </div>

            <div class="mini-mac-console">
              <div class="mini-mac-top">
                <span class="window-dots" aria-hidden="true"><span></span><span></span><span></span></span>
                <span>Per-App Process Socket Router</span>
                <span style="color:#4ce072;">0.0% Idle CPU</span>
              </div>
              <div class="mini-mac-rows">
                <div class="mini-mac-row">
                  <span>Terminal.app · git / ssh</span>
                  <span>utun3 → VLESS Tunnel</span>
                </div>
                <div class="mini-mac-row">
                  <span>Cursor.app · node helpers</span>
                  <span>utun3 → VLESS Tunnel</span>
                </div>
                <div class="mini-mac-row is-direct">
                  <span>Safari.app &amp; Apple Music</span>
                  <span>en0 → Native Direct</span>
                </div>
              </div>
            </div>
          </article>
        </div>
      </div>
    </section>

    <!-- ==================== NATIVE APPLE HARDWARE CRAFT & ICON SYSTEM ==================== -->
    <section class="editorial-band">
      <div class="wrap">
        <div class="split-chapter reverse">
          <div class="hardware-pedestal-stage" data-reveal>
            <div class="staggered-phones">
              <div class="bezel-iphone">
                <img class="shot-light" src="/assets/screenshots/iphone-nodes-light.png" alt="SuperRay Nodes & Balancers" width="540" height="1172" loading="lazy">
                <img class="shot-dark" src="/assets/screenshots/iphone-nodes-dark.png" alt="SuperRay Nodes & Balancers Dark" width="540" height="1172" loading="lazy">
              </div>
              <div class="bezel-iphone">
                <img class="shot-light" src="/assets/screenshots/iphone-create-light.png" alt="SuperRay Guided Protocol Form" width="540" height="1172" loading="lazy">
                <img class="shot-dark" src="/assets/screenshots/iphone-create-dark.png" alt="SuperRay Guided Protocol Form Dark" width="540" height="1172" loading="lazy">
              </div>
            </div>
          </div>

          <div data-reveal style="--reveal-delay:80ms;">
            <h2 class="display-h2">${escapeHtml(t.bento.cards[5].title)}</h2>
            <p class="lead-prose">${escapeHtml(t.bento.cards[5].body)}</p>

            <div class="metric-inline-row">
              <div class="metric-cell">
                <strong>19</strong>
                <span>${escapeHtml(t.nav.protocols)}</span>
              </div>
              <div class="metric-cell">
                <strong>10</strong>
                <span>${escapeHtml(t.pages.devicesStatLabel)}</span>
              </div>
              <div class="metric-cell">
                <strong>0</strong>
                <span>${escapeHtml(t.pages.zeroLogsStatLabel)}</span>
              </div>
            </div>

            <div class="bezel-board" style="margin-bottom:18px;">
              <img class="shot-light" src="/assets/screenshots/brand-overview-board.png" alt="SuperRay App Icons" width="1600" height="900" loading="lazy">
              <img class="shot-dark" src="/assets/screenshots/brand-overview-board-dark.png" alt="SuperRay App Icons Dark" width="1600" height="900" loading="lazy">
            </div>

            <div style="display:flex;flex-wrap:wrap;gap:22px;">
              <a class="chapter-link" href="${downloadHref}">
                <span>${escapeHtml(t.pages.navDownload)}</span>
                <span aria-hidden="true">→</span>
              </a>
              <a class="chapter-link" href="${privacyHref}">
                <span>${escapeHtml(t.pages.navPrivacy)}</span>
                <span aria-hidden="true">→</span>
              </a>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- ==================== ELEVATED 3-CARD DESTINATION PORTALS ==================== -->
    <section class="editorial-band alt" style="padding:54px 0;">
      <div class="wrap">
        <div class="portal-cards-grid">
          <a class="portal-bento-card spotlight-card" href="${macosHref}" data-reveal>
            <div>
              <span class="sr-icon-well tinted">${SF_ICONS.cubeTab}</span>
              <h3>${escapeHtml(t.bento.cards[0].title)}</h3>
              <p>${escapeHtml(t.bento.cards[4].body)}</p>
            </div>
            <span class="chapter-link"><span>${escapeHtml(t.pages.exploreMacCta)}</span><span>→</span></span>
          </a>

          <a class="portal-bento-card spotlight-card" href="${privacyHref}" data-reveal style="--reveal-delay:60ms;">
            <div>
              <span class="sr-icon-well tinted">${SF_ICONS.shield}</span>
              <h3>${escapeHtml(t.pages.transparencyCardTitle)}</h3>
              <p>${escapeHtml(t.pages.transparencyCardBody)}</p>
            </div>
            <span class="chapter-link"><span>${escapeHtml(t.pages.navPrivacy)}</span><span>→</span></span>
          </a>

          <a class="portal-bento-card spotlight-card" href="${downloadHref}" data-reveal style="--reveal-delay:120ms;">
            <div>
              <span class="sr-icon-well tinted">${SF_ICONS.apple}</span>
              <h3>${escapeHtml(t.licensing.title)}</h3>
              <p>${escapeHtml(t.licensing.body)}</p>
            </div>
            <span class="chapter-link"><span>${escapeHtml(t.pages.navDownload)}</span><span>→</span></span>
          </a>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'home',
    pageSlug: '',
    pageTitle: t.seo.title,
    pageDesc: t.seo.description,
    mainHtml
  });
}

/* ==========================================================================
   PAGE 2: /architecture/ — ARCHITECTURAL SCHEMATIC, WORKFLOW STUDIO & 19 PROTOCOLS
   ========================================================================== */
export function renderArchitecturePage(localeMeta, t) {
  const archWf = t.arch.workflow || {
    heading: t.protocols.title,
    sub: t.protocols.subtitle,
    cards: [
      { key: 'create', title: 'One-Step Subscriptions & Guided Manual Creation', desc: t.protocols.subtitle, tags: 'Clash · sing-box · Base64 · QR · JSON' },
      { key: 'nodes', title: t.bento.cards[2].title, desc: t.bento.cards[2].body, tags: 'Round-Robin · 204 Least-Ping · Race' },
      { key: 'diagnosis', title: '4-Stage Fault Diagnosis', desc: 'Step-by-step Network, DNS, Port, and TLS handshake verification.', tags: 'Network → DNS → Port → TLS' }
    ]
  };

  const mainHtml = `
    <section class="page-lead-header studio-grid-stage">
      <div class="wrap">
        <div class="arch-lead-clean">
          <h1 class="display-h1">${escapeHtml(t.arch.title)}</h1>
          <p class="lead-prose">${escapeHtml(t.arch.subtitle)}</p>
          <div class="arch-pill-strip">
            <span class="arch-summary-pill"><span class="trust-chip-dot"></span>${escapeHtml(t.hero.trust1)}</span>
            <span class="arch-summary-pill"><span class="trust-chip-dot"></span>${escapeHtml(t.hero.trust2)}</span>
            <span class="arch-summary-pill"><span class="trust-chip-dot"></span>${escapeHtml(t.nav.protocols)}</span>
          </div>
        </div>

        <!-- Unified 3-Stage Local Execution Schematic Board -->
        <div class="arch-schematic-board" style="margin-top:34px;" data-reveal>
          <div class="arch-pipeline-grid">
            <div class="arch-stage-card is-primary spotlight-card">
              <div>
                <div class="arch-stage-top">
                  <span class="arch-stage-num">01 · LOCAL</span>
                  <span class="sr-icon-well tinted">${SF_ICONS.iphone}</span>
                </div>
                <h3 style="margin-top:12px;">${escapeHtml(t.arch.step1Title)}</h3>
                <p>${escapeHtml(t.arch.step1Body)}</p>
              </div>
              <div class="arch-stage-tags mono">NetworkExtension (utun) · GeoIP · Per-App</div>
            </div>

            <div class="arch-flow-arrow" aria-hidden="true">
              <span class="arch-flow-line"></span>
            </div>

            <div class="arch-stage-card spotlight-card">
              <div>
                <div class="arch-stage-top">
                  <span class="arch-stage-num">02 · ENDPOINT</span>
                  <span class="sr-icon-well">${SF_ICONS.server}</span>
                </div>
                <h3 style="margin-top:12px;">${escapeHtml(t.arch.step2Title)}</h3>
                <p>${escapeHtml(t.arch.step2Body)}</p>
              </div>
              <div class="arch-stage-tags mono">TLS 1.3 · REALITY · QUIC · WireGuard</div>
            </div>

            <div class="arch-flow-arrow" aria-hidden="true">
              <span class="arch-flow-line is-green"></span>
            </div>

            <div class="arch-stage-card spotlight-card">
              <div>
                <div class="arch-stage-top">
                  <span class="arch-stage-num">03 · TARGET</span>
                  <span class="sr-icon-well">${SF_ICONS.routingTab}</span>
                </div>
                <h3 style="margin-top:12px;">${escapeHtml(t.arch.step3Title)}</h3>
                <p>${escapeHtml(t.arch.step3Body)}</p>
              </div>
              <div class="arch-stage-tags mono">Encrypted Tunnel + Native Direct</div>
            </div>
          </div>

          <div class="arch-isolation-bar">
            <div class="arch-isolation-text">
              <span class="arch-status-dot" aria-hidden="true"></span>
              <p><strong>${escapeHtml(t.arch.zeroTitle)}</strong> ${escapeHtml(t.arch.zeroBody)}</p>
            </div>
            <span class="arch-zero-badge mono">0 BYTES RELAYED</span>
          </div>
        </div>
      </div>
    </section>

    <!-- 2. Interactive Visual Workflow Studio (Configure · Load Balance · Diagnose) -->
    <section class="editorial-band alt">
      <div class="wrap">
        <div class="arch-studio-split" data-shot-switcher>
          <div data-reveal>
            <h2 class="display-h2">${escapeHtml(archWf.heading)}</h2>
            <p class="lead-prose" style="margin-bottom:24px;">${escapeHtml(archWf.sub)}</p>

            <div class="arch-workflow-cards">
              ${archWf.cards.map((c, idx) => `
              <button class="arch-wf-card${idx === 0 ? ' is-active' : ''}" type="button" data-shot-target="${escapeHtml(c.key)}">
                <div class="arch-wf-head">
                  <span class="arch-wf-index mono">0${idx + 1}</span>
                  <strong>${escapeHtml(c.title)}</strong>
                </div>
                <p>${escapeHtml(c.desc)}</p>
                <span class="arch-wf-tags mono">${escapeHtml(c.tags)}</span>
              </button>`).join('')}
            </div>
          </div>

          <div class="arch-phone-pedestal" data-reveal style="--reveal-delay:80ms;">
            <div class="arch-pedestal-inner">
              <div class="bezel-iphone arch-showcase-iphone">
                <div class="shot-stack">
                  <div class="shot-pane is-active" data-shot-pane="create">
                    <img class="shot-light" src="/assets/screenshots/iphone-create-light.png" alt="Manual Node Creation" width="540" height="1172">
                    <img class="shot-dark" src="/assets/screenshots/iphone-create-dark.png" alt="Manual Node Creation Dark" width="540" height="1172">
                  </div>
                  <div class="shot-pane" data-shot-pane="nodes">
                    <img class="shot-light" src="/assets/screenshots/iphone-nodes-light.png" alt="Nodes & Load Balancer" width="540" height="1172" loading="lazy">
                    <img class="shot-dark" src="/assets/screenshots/iphone-nodes-dark.png" alt="Nodes & Load Balancer Dark" width="540" height="1172" loading="lazy">
                  </div>
                  <div class="shot-pane" data-shot-pane="diagnosis">
                    <img class="shot-light" src="/assets/screenshots/iphone-diagnosis-light.png" alt="Connection Fault Diagnosis" width="540" height="1172" loading="lazy">
                    <img class="shot-dark" src="/assets/screenshots/iphone-diagnosis-dark.png" alt="Connection Fault Diagnosis Dark" width="540" height="1172" loading="lazy">
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- 3. Complete 19-Protocol Bento Matrix -->
    <section class="editorial-band" id="protocols">
      <div class="wrap">
        <div style="max-width:680px;margin-bottom:28px;" data-reveal>
          <h2 class="display-h2">${escapeHtml(t.protocols.title)}</h2>
          <p class="lead-prose">${escapeHtml(t.protocols.subtitle)}</p>
        </div>

        <div class="proto-bento-grid">
          ${t.protocols.groups.map((grp, idx) => `
          <article class="proto-bento-card spotlight-card" data-reveal style="--reveal-delay:${idx * 45}ms;">
            <div>
              <div class="proto-bento-head">
                <span class="proto-bento-num mono">0${idx + 1}</span>
                <h3>${escapeHtml(grp.title)}</h3>
              </div>
              <p>${escapeHtml(grp.desc)}</p>
            </div>
            <div class="proto-chip-cloud">
              ${grp.items.map((item) => `<span class="proto-spec-chip">${escapeHtml(item)}</span>`).join('')}
            </div>
          </article>`).join('')}
        </div>
      </div>
    </section>

    <!-- 4. Tool vs. Commercial VPN Comparison -->
    <section class="editorial-band alt">
      <div class="wrap">
        <div style="max-width:680px;margin-bottom:24px;" data-reveal>
          <h2 class="display-h2">${escapeHtml(t.arch.compareHeading || t.arch.title)}</h2>
        </div>
        <div class="clean-table-wrap" data-reveal>
          <table class="clean-table">
            <thead>
              <tr>
                <th>${escapeHtml(t.arch.tableHeaders[0])}</th>
                <th class="sr-col">${escapeHtml(t.arch.tableHeaders[1])}</th>
                <th>${escapeHtml(t.arch.tableHeaders[2])}</th>
              </tr>
            </thead>
            <tbody>
              ${t.arch.tableRows.map((row) => `
              <tr>
                <td><strong>${escapeHtml(row[0])}</strong></td>
                <td class="sr-col"><span class="cmp-check" aria-hidden="true">✓</span>${escapeHtml(row[1])}</td>
                <td style="color:var(--ink-2);">${escapeHtml(row[2])}</td>
              </tr>`).join('')}
            </tbody>
          </table>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'architecture',
    pageSlug: 'architecture',
    pageTitle: `${t.nav.architecture} — SuperRay`,
    pageDesc: t.arch.subtitle,
    mainHtml
  });
}

/* ==========================================================================
   PAGE 3: /routing/ — SMART IP SPLIT-ROUTING & SCENE AUTOMATION WORKBENCH
   ========================================================================== */
export function renderRoutingPage(localeMeta, t) {
  const countries = [
    { code: 'cn', label: 'CN', on: false },
    { code: 'hk', label: 'HK', on: true },
    { code: 'jp', label: 'JP', on: true },
    { code: 'sg', label: 'SG', on: true },
    { code: 'kr', label: 'KR', on: false },
    { code: 'us', label: 'US', on: false },
    { code: 'de', label: 'DE', on: false },
    { code: 'gb', label: 'GB', on: false },
    { code: 'fr', label: 'FR', on: false }
  ];

  const mainHtml = `
    <section class="page-lead-header studio-grid-stage">
      <div class="wrap">
        <div class="split-chapter">
          <div>
            <h1 class="display-h1">${escapeHtml(t.bento.cards[1].title)}</h1>
            <p class="lead-prose">${escapeHtml(t.bento.cards[1].body)}</p>

            <div class="arch-pill-strip">
              <span class="arch-summary-pill">240+ 3:2 Flags</span>
              <span class="arch-summary-pill">Xray · Clash · .list</span>
              <span class="arch-summary-pill">Offline GeoIP / GeoSite</span>
            </div>
          </div>

          <!-- Composed Widescreen + iPhone Duo Hardware Stage -->
          <div class="routing-duo-stage">
            <div class="bezel-board">
              <img class="shot-light" src="/assets/screenshots/wide-routing-light.png" alt="SuperRay Split-Routing" width="1500" height="1290">
              <img class="shot-dark" src="/assets/screenshots/wide-routing-dark.png" alt="SuperRay Split-Routing Dark" width="1500" height="1290">
            </div>
            <div class="routing-duo-iphone bezel-iphone">
              <img class="shot-light" src="/assets/screenshots/iphone-routing-light.png" alt="SuperRay iOS Routing" width="540" height="1172">
              <img class="shot-dark" src="/assets/screenshots/iphone-routing-dark.png" alt="SuperRay iOS Routing Dark" width="540" height="1172">
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- Unified Interactive GeoIP & Rule Engine Workbench -->
    <section class="editorial-band alt" style="padding:58px 0;">
      <div class="wrap">
        <div class="studio-workbench-shell" id="routing-simulator" data-reveal
             data-verdict-direct="${escapeHtml(t.pages.uiDirect)}"
             data-verdict-proxy="${escapeHtml(t.pages.uiTunnelVerdict || 'Tunnel (utun)')}"
             data-verdict-blocked="${escapeHtml(t.pages.uiBlockedVerdict || 'Blocked')}">
          <div class="studio-workbench-bar">
            <span class="window-dots" aria-hidden="true"><span></span><span></span><span></span></span>
            <span class="mono" style="font-size:11.6px;color:var(--ink-2);font-weight:580;">SuperRay GeoIP &amp; Rule Engine · RFC 5737 Sandbox</span>
            <span class="mono" style="font-size:11.3px;color:var(--accent);">utun0 · Local</span>
          </div>

          <div class="routing-simulator-grid">
            <div class="routing-sim-pane">
              <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;margin-bottom:14px;">
                <strong style="font-size:15.5px;">${escapeHtml(t.pages.uiByRegion)}</strong>
                <div class="sr-segmented">
                  <button class="sr-seg-btn is-active" type="button" data-policy-btn="bypass-selected">${escapeHtml(t.pages.uiBypassSelected)}</button>
                  <button class="sr-seg-btn" type="button" data-policy-btn="proxy-selected">${escapeHtml(t.pages.uiProxySelected)}</button>
                </div>
              </div>

              <div class="ip-recommend-strip">
                <span style="display:inline-flex;align-items:center;gap:8px;">
                  <img class="flag-img" src="/assets/flags/cn.png" alt="CN">
                  <span>${escapeHtml(t.pages.uiAutoIpRecommend)}</span>
                </span>
                <button type="button" data-adopt-recommend style="color:var(--accent);font-weight:660;font-size:12.5px;">+ CN</button>
              </div>

              <div class="country-flag-grid">
                ${countries.map((c) => `
                <button class="country-toggle-chip${c.on ? ' is-selected' : ''}" type="button" data-country="${c.code}">
                  <img class="flag-img" src="/assets/flags/${c.code}.png" alt="${c.label}">
                  <span>${c.label}</span>
                </button>`).join('')}
              </div>

              <div class="sr-divider" style="margin:16px 0;"></div>

              <div style="display:flex;align-items:center;justify-content:space-between;padding:5px 0;">
                <div>
                  <div style="font-size:13.8px;font-weight:600;">${escapeHtml(t.pages.uiLanDirect)}</div>
                  <div class="mono" style="font-size:11.5px;color:var(--ink-2);">192.168.0.0/16 · AirDrop · NAS</div>
                </div>
                <button class="ios-switch" type="button" role="switch" aria-checked="true" data-sim-switch="lan" aria-label="LAN Interconnect"></button>
              </div>

              <div class="sr-divider"></div>

              <div style="display:flex;align-items:center;justify-content:space-between;padding:5px 0;">
                <div>
                  <div style="font-size:13.8px;font-weight:600;">${escapeHtml(t.pages.uiAdBlock)}</div>
                  <div class="mono" style="font-size:11.5px;color:var(--ink-2);">GeoSite Category-Ads</div>
                </div>
                <button class="ios-switch" type="button" role="switch" aria-checked="true" data-sim-switch="adblock" aria-label="Ad Block"></button>
              </div>
            </div>

            <div class="routing-sim-pane">
              <strong style="font-size:15.5px;display:block;margin-bottom:6px;">${escapeHtml(t.pages.routePreviewHeading)}</strong>
              <p style="margin:0 0 12px;font-size:12.8px;color:var(--ink-2);">${escapeHtml(t.pages.uiClickFlagsHint)}</p>

              <div class="live-packet-table">
                <div class="packet-route-row" data-sample-dest data-dest-cc="cn">
                  <span style="display:inline-flex;align-items:center;gap:8px;"><img class="flag-img" src="/assets/flags/cn.png" alt="CN"><span class="mono">198.51.100.18 (CN)</span></span>
                  <span class="route-verdict proxy">Tunnel</span>
                </div>
                <div class="packet-route-row" data-sample-dest data-dest-cc="jp">
                  <span style="display:inline-flex;align-items:center;gap:8px;"><img class="flag-img" src="/assets/flags/jp.png" alt="JP"><span class="mono">203.0.113.88 (JP)</span></span>
                  <span class="route-verdict direct">Direct</span>
                </div>
                <div class="packet-route-row" data-sample-dest data-dest-cc="us">
                  <span style="display:inline-flex;align-items:center;gap:8px;"><img class="flag-img" src="/assets/flags/us.png" alt="US"><span class="mono">192.0.2.44 (US)</span></span>
                  <span class="route-verdict proxy">Tunnel</span>
                </div>
                <div class="packet-route-row" data-sample-dest data-dest-kind="lan">
                  <span class="mono">192.168.1.20 · Local LAN</span>
                  <span class="route-verdict direct">LAN · Direct</span>
                </div>
                <div class="packet-route-row" data-sample-dest data-dest-kind="ad">
                  <span class="mono">ads.example.invalid</span>
                  <span class="route-verdict blocked">Blocked</span>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- Scene Automation & Multi-Format Rule Code Studio -->
    <section class="editorial-band">
      <div class="wrap">
        <div class="split-chapter">
          <div data-reveal>
            <h2 class="display-h2">${escapeHtml(t.bento.cards[3].title)}</h2>
            <p class="lead-prose" style="margin-bottom:20px;">${escapeHtml(t.bento.cards[3].body)}</p>

            <div class="cc-tile-demo lg-pill" style="border-radius:22px;">
              <div style="display:flex;align-items:center;gap:12px;">
                <span class="sr-icon-well tinted" style="border-radius:50%;width:42px;height:42px;">
                  <img src="/assets/logo-mark.svg" alt="" style="width:22px;">
                </span>
                <div>
                  <div style="font-size:14px;font-weight:650;">${escapeHtml(t.pages.uiControlCenterTitle || 'Control Center')}</div>
                  <div style="font-size:12.2px;color:var(--ink-2);">${escapeHtml(t.pages.uiControlCenterSub || '1-Tap Silent Connect')}</div>
                </div>
              </div>
              <button class="ios-switch" type="button" role="switch" aria-checked="true" data-standalone-switch aria-label="Control Center"></button>
            </div>

            <div class="scene-policy-mini mono">
              <div class="scene-policy-row">
                <span>Wi-Fi · Studio-5G</span>
                <span style="color:#1c9c42;">Direct Standby</span>
              </div>
              <div class="scene-policy-row">
                <span>Wi-Fi · Public-Hotspot</span>
                <span style="color:var(--accent);">Tokyo Edge · VLESS</span>
              </div>
              <div class="scene-policy-row">
                <span>Cellular · 5G / LTE</span>
                <span style="color:var(--accent);">Asia Least-Ping Pool</span>
              </div>
            </div>
          </div>

          <div class="code-studio-card" data-reveal style="--reveal-delay:80ms;">
            <div class="code-studio-bar" data-tab-group="rule-code">
              <div style="display:flex;align-items:center;gap:10px;flex-wrap:wrap;">
                <span class="window-dots" aria-hidden="true"><span></span><span></span><span></span></span>
                <div style="display:flex;gap:4px;flex-wrap:wrap;">
                  <button class="code-tab-btn is-active" type="button" data-tab-target="clash">Clash YAML</button>
                  <button class="code-tab-btn" type="button" data-tab-target="xray">Xray JSON</button>
                  <button class="code-tab-btn" type="button" data-tab-target="surge">Surge .list</button>
                </div>
              </div>
              <span class="mono" style="font-size:11px;color:#4ce072;">superray://routing</span>
            </div>

            <pre class="code-pane is-active" data-tab-pane-group="rule-code" data-tab-pane="clash"><code>rules:
  - DOMAIN-SUFFIX,github.com,PROXY
  - GEOIP,CN,DIRECT,no-resolve
  - IP-CIDR,192.168.0.0/16,DIRECT
  - MATCH,PROXY</code></pre>

            <pre class="code-pane" data-tab-pane-group="rule-code" data-tab-pane="xray"><code>{
  "routing": {
    "domainStrategy": "IPIfNonMatch",
    "rules": [
      { "type": "field", "ip": ["geoip:private"], "outboundTag": "direct" },
      { "type": "field", "ip": ["geoip:jp", "geoip:sg"], "outboundTag": "proxy" }
    ]
  }
}</code></pre>

            <pre class="code-pane" data-tab-pane-group="rule-code" data-tab-pane="surge"><code>DOMAIN-SUFFIX,developer.apple.com
IP-CIDR,198.51.100.0/24,no-resolve
IP-CIDR,203.0.113.0/24,no-resolve</code></pre>
          </div>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'routing',
    pageSlug: 'routing',
    pageTitle: `${t.pages.navRouting} — SuperRay`,
    pageDesc: t.bento.cards[1].body,
    mainHtml
  });
}

/* ==========================================================================
   PAGE 4: /macos/ — MACOS PER-APP GLOBAL VPN & INSTRUMENT TOOLBOX
   ========================================================================== */
export function renderMacosPage(localeMeta, t) {
  const macApps = [
    { id: 'terminal', name: 'Terminal.app', sub: 'git · ssh · curl child processes', color: '#1f2937', glyph: '>_', on: true },
    { id: 'cursor', name: 'Cursor.app', sub: 'Electron + node helpers', color: '#066ff0', glyph: 'Cu', on: true },
    { id: 'xcode', name: 'Xcode.app', sub: 'swift-package · Simulator', color: '#2563eb', glyph: 'Xc', on: true },
    { id: 'safari', name: 'Safari.app', sub: 'WebKit.Networking', color: '#0ea5e9', glyph: 'Sf', on: false },
    { id: 'music', name: 'Apple Music & Finder', sub: 'Local media & AirDrop', color: '#e11d48', glyph: '♪', on: false }
  ];

  const mainHtml = `
    <section class="page-lead-header studio-grid-stage">
      <div class="wrap">
        <div class="split-chapter">
          <div>
            <h1 class="display-h1">${escapeHtml(t.bento.cards[0].title)}</h1>
            <p class="lead-prose">${escapeHtml(t.bento.cards[0].body)}</p>

            <div class="arch-pill-strip">
              <span class="arch-summary-pill">Darwin libproc</span>
              <span class="arch-summary-pill">Menu Bar Monitor</span>
              <span class="arch-summary-pill">&lt; 0.5% Idle CPU</span>
            </div>
          </div>

          <!-- Authentic macOS Window Chrome Frame -->
          <div class="macos-window-frame">
            <div class="macos-window-titlebar">
              <span class="window-dots" aria-hidden="true"><span></span><span></span><span></span></span>
              <span class="macos-window-label">SuperRay — macOS Native · Apple Silicon</span>
              <span class="mono" style="font-size:11px;color:var(--accent);">utun3</span>
            </div>
            <img class="shot-light" src="/assets/screenshots/wide-connect-light.png" alt="SuperRay Desktop Cockpit" width="1500" height="985">
            <img class="shot-dark" src="/assets/screenshots/wide-connect-dark.png" alt="SuperRay Desktop Cockpit Dark" width="1500" height="985">
          </div>
        </div>
      </div>
    </section>

    <section class="editorial-band alt" style="padding:58px 0;">
      <div class="wrap">
        <div class="per-app-workbench" id="per-app-board" data-reveal>
          <div class="sr-surface-group" style="padding:24px;">
            <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:14px;">
              <strong style="font-size:16.2px;">${escapeHtml(t.stage.perAppLabel)}</strong>
              <span class="mono" style="font-size:12px;color:var(--accent);background:var(--accent-soft);padding:3.5px 10px;border-radius:999px;"><strong data-active-app-count>3</strong> Apps → VPN</span>
            </div>
            <div>
              ${macApps.map((a) => `
              <div class="mac-app-row">
                <div class="mac-app-info">
                  <span class="mac-app-glyph" style="background:${a.color};">${a.glyph}</span>
                  <div>
                    <div style="font-size:13.8px;font-weight:620;">${escapeHtml(a.name)}</div>
                    <div style="font-size:11.8px;color:var(--ink-2);">${escapeHtml(a.sub)}</div>
                  </div>
                </div>
                <button class="ios-switch" type="button" role="switch" aria-checked="${a.on ? 'true' : 'false'}" data-mac-app-switch="${a.id}" aria-label="${escapeHtml(a.name)}"></button>
              </div>`).join('')}
            </div>
          </div>

          <div class="socket-tree-log" style="display:flex;flex-direction:column;justify-content:space-between;">
            <div>
              <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px;padding-bottom:10px;border-bottom:1px solid rgba(255,255,255,0.08);">
                <span style="display:inline-flex;align-items:center;gap:10px;">
                  <span class="window-dots" aria-hidden="true"><span></span><span></span><span></span></span>
                  <span style="color:#fff;font-weight:640;">Per-App Process Socket Router</span>
                </span>
                <span style="color:#4ce072;">0.0% Idle CPU</span>
              </div>
              <div style="display:grid;gap:7px;">
                ${macApps.map((a) => `
                <div class="socket-line ${a.on ? 'is-tun' : 'is-direct'}" data-socket-app="${a.id}">
                  <span>${escapeHtml(a.name)}</span>
                  <span data-socket-route>${a.on ? 'utun3 → VLESS Tunnel' : 'en0 → Native Direct'}</span>
                </div>`).join('')}
              </div>
            </div>

            <div style="margin-top:16px;">
              <div style="display:flex;align-items:center;justify-content:space-between;font-size:11px;color:#8c93a6;margin-bottom:6px;">
                <span>${escapeHtml(t.pages.uiLiveWaveform)}</span>
                <span><span style="color:#4DA3FF;">●</span> Tunnel &nbsp; <span style="color:#34C759;">●</span> Direct</span>
              </div>
              <div class="sr-waveform-box" style="background:rgba(255,255,255,0.04);">
                <canvas class="sr-waveform-canvas"></canvas>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- 4-Card Instrument Bento Toolbox with Embedded Telemetry Previews -->
    <section class="editorial-band">
      <div class="wrap">
        <h2 class="display-h2" style="margin-bottom:26px;" data-reveal>${escapeHtml(t.stage.tabToolbox)}</h2>

        <div class="mac-toolbox-bento">
          <article class="mac-tool-card spotlight-card" data-reveal>
            <div>
              <span class="sr-icon-well tinted" style="margin-bottom:14px;">${SF_ICONS.cubeTab}</span>
              <h3 style="margin:0 0 6px;font-size:17px;">${escapeHtml(t.stage.toolCapture)}</h3>
              <p style="margin:0;font-size:13.6px;color:var(--ink-2);">${escapeHtml(t.pages.macToolCaptureDesc)}</p>
            </div>
            <div class="mac-tool-telemetry">
              <div>CONNECT api.github.com:443 · TLS 1.3 · 28 ms</div>
              <div style="color:var(--accent);">utun3 → Tokyo Edge · VLESS (200 OK)</div>
            </div>
          </article>

          <article class="mac-tool-card spotlight-card" data-reveal style="--reveal-delay:50ms;">
            <div>
              <span class="sr-icon-well tinted" style="margin-bottom:14px;">${SF_ICONS.routingTab}</span>
              <h3 style="margin:0 0 6px;font-size:17px;">${escapeHtml(t.stage.toolSandbox)}</h3>
              <p style="margin:0;font-size:13.6px;color:var(--ink-2);">${escapeHtml(t.pages.macToolSandboxDesc)}</p>
            </div>
            <div class="mac-tool-telemetry">
              <div>Query: developer.apple.com (198.51.100.24)</div>
              <div style="color:#1c9c42;">Matched: Clash Rule #1 → Proxy Tunnel</div>
            </div>
          </article>

          <article class="mac-tool-card spotlight-card" data-reveal style="--reveal-delay:100ms;">
            <div>
              <span class="sr-icon-well tinted" style="margin-bottom:14px;">${SF_ICONS.globe}</span>
              <h3 style="margin:0 0 6px;font-size:17px;">${escapeHtml(t.stage.toolDns)}</h3>
              <p style="margin:0;font-size:13.6px;color:var(--ink-2);">${escapeHtml(t.pages.macToolDnsDesc)}</p>
            </div>
            <div class="mac-tool-telemetry">
              <div>DoH 1.1.1.1: 14 ms ✓ &nbsp;|&nbsp; DoT 8.8.8.8: 19 ms ✓</div>
              <div style="color:var(--ink-3);">RFC 8484 Encrypted Resolver Verified</div>
            </div>
          </article>

          <article class="mac-tool-card spotlight-card" data-reveal style="--reveal-delay:150ms;">
            <div>
              <span class="sr-icon-well tinted" style="margin-bottom:14px;">${SF_ICONS.qr}</span>
              <h3 style="margin:0 0 6px;font-size:17px;">${escapeHtml(t.pages.macToolQrTitle)}</h3>
              <p style="margin:0;font-size:13.6px;color:var(--ink-2);">${escapeHtml(t.pages.macToolQrDesc)}</p>
            </div>
            <div class="mac-tool-telemetry">
              <div>Display #1 Region Scan → QR Detected</div>
              <div style="color:var(--accent);">vless://203.0.113.88:443 · Imported ✓</div>
            </div>
          </article>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'macos',
    pageSlug: 'macos',
    pageTitle: `${t.nav.macosPro} — SuperRay`,
    pageDesc: t.bento.cards[0].body,
    mainHtml
  });
}

/* ==========================================================================
   PAGE 5: /download/ — PLATFORMS, 10-DEVICE CONSTELLATION, QUICK START & FAQ
   ========================================================================== */
export function renderDownloadPage(localeMeta, t) {
  const privacyHref = localeUrlPath(localeMeta.slug, 'privacy');
  const dl = t.dl || {};
  const platforms = dl.platforms || [];
  const rules = dl.rules || [];
  const quickSteps = dl.steps || [];

  const mainHtml = `
    <section class="page-lead-header studio-grid-stage" style="padding-bottom:52px;">
      <div class="wrap">
        <div class="dl-hero-head">
          <div>
            <h1 class="display-h1">${escapeHtml(dl.title || t.pages.navDownload)}</h1>
            <p class="lead-prose">${escapeHtml(dl.subtitle || t.licensing.body)}</p>
          </div>
          <div class="dl-hero-cta-box">
            <a class="btn-brand" href="${APP_STORE_SEARCH_URL}" target="_blank" rel="noopener">
              ${SF_ICONS.apple}
              <span>${escapeHtml(t.hero.primaryCta)}</span>
            </a>
            <span class="dl-ver-note mono">SuperRay v${APP_VERSION} · iPhone · iPad · Mac</span>
          </div>
        </div>

        <!-- Functional 1-Purchase → 10-Device Seat Constellation Strip -->
        <div class="seat-constellation-bar" data-reveal>
          <div class="seat-devices-visual">
            <span class="seat-device-pill">${SF_ICONS.iphone}<span>iPhone &amp; Duo</span></span>
            <span class="seat-device-pill">${SF_ICONS.ipad}<span>iPad</span></span>
            <span class="seat-device-pill">${SF_ICONS.mac}<span>Mac</span></span>
          </div>
          <div class="seat-meta-badges">
            <span class="arch-zero-badge mono">1 APPLE ID → 10 DEVICES</span>
            <span class="dl-req-badge mono">StoreKit 2</span>
          </div>
        </div>

        <div class="dl-platform-grid" data-reveal>
          ${platforms.map((pf) => `
          <article class="dl-platform-card spotlight-card">
            <div>
              <div class="dl-platform-top">
                <span class="sr-icon-well tinted">${SF_ICONS[pf.icon] || SF_ICONS.apple}</span>
                <span class="dl-req-badge mono">${escapeHtml(pf.req)}</span>
              </div>
              <h2>${escapeHtml(pf.name)}</h2>
              <p>${escapeHtml(pf.desc)}</p>
            </div>
            <a class="dl-card-store-link" href="${APP_STORE_SEARCH_URL}" target="_blank" rel="noopener">
              ${SF_ICONS.apple}
              <span>${escapeHtml(dl.storeBtn || 'App Store')}</span>
              <span aria-hidden="true">→</span>
            </a>
          </article>`).join('')}
        </div>
      </div>
    </section>

    <!-- Transparent One-Time Purchase & 10-Device Seat Rules -->
    <section class="editorial-band alt" id="licensing" style="padding:58px 0;">
      <div class="wrap">
        <div style="max-width:680px;margin-bottom:28px;" data-reveal>
          <h2 class="display-h2">${escapeHtml(t.licensing.title)}</h2>
          <p class="lead-prose">${escapeHtml(t.licensing.body)}</p>
        </div>

        <div class="dl-rules-grid">
          ${rules.map((r, idx) => `
          <article class="dl-rule-card spotlight-card" data-reveal style="--reveal-delay:${idx * 50}ms;">
            <div class="dl-rule-head">
              <span class="dl-rule-num mono">0${idx + 1}</span>
              <h3>${escapeHtml(r.title)}</h3>
            </div>
            <p>${escapeHtml(r.desc)}</p>
          </article>`).join('')}
        </div>
      </div>
    </section>

    <!-- 3-Step Quick Start + Official Technical Specifications -->
    <section class="editorial-band" style="padding:58px 0;">
      <div class="wrap">
        <div class="dl-specs-split">
          <div data-reveal>
            <h2 class="display-h2" style="font-size:23px;margin-bottom:18px;">${escapeHtml(dl.stepsHeading || 'Quick Start')}</h2>
            <div class="dl-steps-list">
              ${quickSteps.map((st, idx) => `
              <div class="dl-step-item">
                <span class="dl-step-circle mono">${idx + 1}</span>
                <div>
                  <strong>${escapeHtml(st.title)}</strong>
                  <p>${escapeHtml(st.desc)}</p>
                </div>
              </div>`).join('')}
            </div>
          </div>

          <div class="sr-surface-group" style="padding:26px;" data-reveal style="--reveal-delay:80ms;">
            <h3 style="margin:0 0 14px;font-size:17.5px;">${escapeHtml(t.specs.heading)}</h3>
            <dl class="spec-sheet-dl">
              <div><dt>${escapeHtml(t.specs.appNameLabel)}</dt><dd>SuperRay</dd></div>
              <div><dt>${escapeHtml(t.specs.versionLabel)}</dt><dd class="mono">v${APP_VERSION}</dd></div>
              <div><dt>${escapeHtml(t.specs.platformsLabel)}</dt><dd>iPhone · iPhone Duo · iPad · Mac</dd></div>
              <div><dt>${escapeHtml(t.specs.languagesLabel)}</dt><dd>${escapeHtml(t.specs.languagesValue)}</dd></div>
              <div><dt>${escapeHtml(t.specs.techProviderLabel)}</dt><dd>${TECH_PROVIDER_LEGAL}</dd></div>
              <div><dt>${escapeHtml(t.specs.supportLabel)}</dt><dd><a href="mailto:${SUPPORT_EMAIL}" style="color:var(--accent);">${SUPPORT_EMAIL}</a></dd></div>
              <div><dt>${escapeHtml(t.specs.subFormatsLabel || 'Subscription Formats')}</dt><dd class="mono">URI / Base64 · Clash · sing-box · .ovpn · .conf</dd></div>
              <div><dt>${escapeHtml(t.specs.routingFormatsLabel)}</dt><dd class="mono">Xray · Clash · .list</dd></div>
              <div style="grid-column:1 / -1;"><dt>${escapeHtml(t.specs.dataPolicyLabel)}</dt><dd>${escapeHtml(t.specs.dataPolicyValue)}</dd></div>
            </dl>
            <div style="margin-top:16px;display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;font-size:12.6px;color:var(--ink-2);">
              <span>${escapeHtml(t.oss.outerCaption)}</span>
              <a href="${privacyHref}#open-source" style="color:var(--accent);font-weight:630;">${escapeHtml(t.oss.buttonLabel)} →</a>
            </div>
          </div>
        </div>
      </div>
    </section>

    <!-- FAQ -->
    <section class="editorial-band alt" id="faq" style="padding:58px 0 72px;">
      <div class="wrap" style="max-width:880px;">
        <h2 class="display-h2" style="margin-bottom:24px;" data-reveal>${escapeHtml(t.faq.title)}</h2>
        <div class="faq-card-frame" data-reveal>
          <div class="faq-stack">
            ${t.faq.items.map((item, idx) => `
            <details class="faq-row"${idx === 0 ? ' open' : ''}>
              <summary>
                <span>${escapeHtml(item.q)}</span>
                <span class="faq-plus" aria-hidden="true">+</span>
              </summary>
              <div class="faq-body">${escapeHtml(item.a)}</div>
            </details>`).join('')}
          </div>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'download',
    pageSlug: 'download',
    pageTitle: `${t.pages.navDownload} — SuperRay`,
    pageDesc: dl.subtitle || t.licensing.body,
    mainHtml
  });
}

/* ==========================================================================
   PAGE 6: /privacy/ — APPLE PRIVACY LABEL, PERMISSIONS & 0-GPL OPEN-SOURCE
   ========================================================================== */
export function renderPrivacyPage(localeMeta, t) {
  const ossItems = [
    { name: 'Xray-core', lic: 'MPL-2.0', url: 'https://github.com/XTLS/Xray-core', desc: t.oss.items.xray },
    { name: 'Tor', lic: 'BSD-3-Clause', url: 'https://gitlab.torproject.org/tpo/core/tor', desc: t.oss.items.tor },
    { name: 'quic-go', lic: 'MIT', url: 'https://github.com/quic-go/quic-go', desc: t.oss.items.quicgo },
    { name: 'uTLS & Go x/crypto', lic: 'BSD-3-Clause', url: 'https://github.com/refraction-networking/utls', desc: t.oss.items.utls },
    { name: 'domain-list-community & geoip', lic: 'MIT / CC-BY-SA-4.0', url: 'https://github.com/v2fly/domain-list-community', desc: t.oss.items.geodata }
  ];

  const mainHtml = `
    <section class="page-lead-header studio-grid-stage">
      <div class="wrap">
        <div style="max-width:760px;">
          <h1 class="display-h1">${escapeHtml(t.pages.transparencyCardTitle)}</h1>
          <p class="lead-prose">${escapeHtml(t.pages.transparencyCardBody)}</p>
        </div>

        <!-- Apple App Store Privacy Nutrition Label Verification Banner -->
        <div class="privacy-nutrition-banner" data-reveal>
          <div class="privacy-nutrition-left">
            <span class="privacy-shield-badge">${SF_ICONS.shield}</span>
            <div>
              <strong style="display:block;font-size:16px;letter-spacing:-0.015em;">${escapeHtml(t.specs.dataPolicyValue)}</strong>
              <span style="font-size:13px;color:var(--ink-2);">${escapeHtml(t.specs.techProviderLabel)}: ${TECH_PROVIDER_LEGAL}</span>
            </div>
          </div>
          <div class="privacy-pillars">
            <span class="privacy-pillar-chip">0 Bytes Logged</span>
            <span class="privacy-pillar-chip">AES-256-GCM E2EE</span>
            <span class="privacy-pillar-chip">0-GPL Permissive OSS</span>
          </div>
        </div>
      </div>
    </section>

    <!-- 1. System Permissions Public Transparency Matrix -->
    <section class="editorial-band alt" id="permissions" style="padding:56px 0;">
      <div class="wrap">
        <h2 class="display-h2" style="margin-bottom:8px;" data-reveal>${escapeHtml(t.pages.permissionsHeading)}</h2>
        <p class="lead-prose" style="margin-bottom:26px;font-size:15px;" data-reveal>${escapeHtml(t.pages.permissionsSub)}</p>

        <div class="perm-grid">
          ${t.pages.permissionsList.map((perm) => `
          <div class="perm-card spotlight-card" data-reveal>
            <div class="perm-card-head">
              <strong>${escapeHtml(perm.name)}</strong>
              <span class="perm-scope-tag">${escapeHtml(perm.scope)}</span>
            </div>
            <p>${escapeHtml(perm.desc)}</p>
          </div>`).join('')}
        </div>
      </div>
    </section>

    <!-- 2. Open-Source Kernels & Licenses Public Disclosure -->
    <section class="editorial-band" id="open-source" style="padding:56px 0;">
      <div class="wrap">
        <h2 class="display-h2" style="margin-bottom:8px;" data-reveal>${escapeHtml(t.oss.modalTitle)}</h2>
        <p class="lead-prose" style="margin-bottom:26px;font-size:15px;" data-reveal>${escapeHtml(t.oss.modalIntro)}</p>

        <div class="oss-public-grid">
          ${ossItems.map((it) => `
          <div class="oss-public-card spotlight-card" data-reveal>
            <div>
              <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:10px;">
                <a href="${it.url}" target="_blank" rel="noopener" style="font-size:16px;font-weight:670;">${escapeHtml(it.name)} ↗</a>
                <span class="oss-lic-badge">${escapeHtml(it.lic)}</span>
              </div>
              <p style="margin:0;font-size:13.5px;color:var(--ink-2);line-height:1.62;">${escapeHtml(it.desc)}</p>
            </div>
            <a href="${it.url}" target="_blank" rel="noopener" class="mono" style="font-size:11.5px;color:var(--accent);">${escapeHtml(it.url.replace('https://', ''))}</a>
          </div>`).join('')}
        </div>
      </div>
    </section>

    <!-- 3. 2-Column Editorial Privacy Policy & Client Tool Terms -->
    <section class="editorial-band alt" style="padding:56px 0 72px;">
      <div class="wrap">
        <div class="privacy-editorial-layout">
          <aside class="privacy-sticky-meta" data-reveal>
            <h2 class="display-h2" style="font-size:21px;margin-bottom:8px;">${escapeHtml(t.privacy.title)}</h2>
            <p style="margin:0 0 16px;font-size:12.8px;color:var(--ink-3);">${escapeHtml(t.privacy.updatedLabel)}</p>
            <div class="sr-divider"></div>
            <div style="display:grid;gap:8px;font-size:13px;color:var(--ink-2);">
              <div><strong style="color:var(--ink);">${escapeHtml(t.specs.techProviderLabel)}:</strong> ${TECH_PROVIDER_LEGAL}</div>
              <div><strong style="color:var(--ink);">Email:</strong> <a href="mailto:${SUPPORT_EMAIL}" style="color:var(--accent);">${SUPPORT_EMAIL}</a></div>
              <div class="mono" style="font-size:11.8px;color:var(--ink-3);">SuperRay v${APP_VERSION} · iOS / iPadOS / macOS</div>
            </div>
          </aside>

          <div class="sr-surface-group" style="padding:28px 30px;display:grid;gap:22px;" data-reveal>
            ${t.privacy.sections.map((sec) => `
            <section>
              <h3 style="margin:0 0 6px;font-size:16.5px;">${escapeHtml(sec.h)}</h3>
              <p style="margin:0;font-size:14.2px;color:var(--ink-2);line-height:1.72;">${escapeHtml(sec.p)}</p>
            </section>`).join('')}
          </div>
        </div>
      </div>
    </section>
  `;

  return renderDocumentShell({
    localeMeta,
    t,
    pageKey: 'privacy',
    pageSlug: 'privacy',
    pageTitle: `${t.pages.transparencyCardTitle} — SuperRay`,
    pageDesc: t.privacy.metaDescription,
    mainHtml
  });
}
