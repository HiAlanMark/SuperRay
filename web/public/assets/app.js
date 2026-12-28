/* ==========================================================================
   SuperRay Official Tool Website — Interactive UI & Motion Engine
   ========================================================================== */
(function () {
  const docEl = document.documentElement;
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // 1. Light / Dark Theme Toggle
  const themeBtn = document.getElementById('theme-toggle-btn');
  if (themeBtn) {
    themeBtn.addEventListener('click', () => {
      const next = docEl.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
      docEl.setAttribute('data-theme', next);
      try { localStorage.setItem('superray_theme', next); } catch (_) {}
      drawAllWaveforms();
    });
  }

  // 2. Gliding Spring Active Pill in Top Primary Navigation Bar
  const primaryNav = document.querySelector('.primary-nav');
  if (primaryNav) {
    const glidePill = primaryNav.querySelector('.nav-glide-pill');
    const items = primaryNav.querySelectorAll('.nav-item');
    const currentItem = primaryNav.querySelector('.nav-item.is-current');

    function moveGlideTo(el) {
      if (!glidePill || !el) return;
      const navRect = primaryNav.getBoundingClientRect();
      const elRect = el.getBoundingClientRect();
      if (elRect.width <= 0) return;
      primaryNav.classList.add('has-glide');
      glidePill.style.width = `${elRect.width}px`;
      glidePill.style.transform = `translate3d(${elRect.left - navRect.left}px, 0, 0)`;
      glidePill.classList.add('is-ready');
    }

    if (currentItem) {
      requestAnimationFrame(() => moveGlideTo(currentItem));
      window.addEventListener('resize', () => moveGlideTo(currentItem));
      items.forEach((item) => {
        item.addEventListener('mouseenter', () => moveGlideTo(item));
      });
      primaryNav.addEventListener('mouseleave', () => moveGlideTo(currentItem));
    }
  }

  // 3. Mobile Navigation Drawer
  const mobileMenuBtn = document.getElementById('mobile-menu-btn');
  const mobileDrawer = document.getElementById('mobile-drawer');
  if (mobileMenuBtn && mobileDrawer) {
    mobileMenuBtn.addEventListener('click', () => {
      const open = mobileDrawer.classList.toggle('is-open');
      mobileMenuBtn.setAttribute('aria-expanded', String(open));
    });
  }

  // 4. Language Switcher Dropdown & Persist Manual Language Choice
  const langDropdown = document.getElementById('lang-dropdown');
  const langBtn = document.getElementById('lang-btn');
  if (langDropdown && langBtn) {
    langBtn.addEventListener('click', (e) => {
      e.stopPropagation();
      const open = langDropdown.classList.toggle('is-open');
      langBtn.setAttribute('aria-expanded', String(open));
    });
    document.addEventListener('click', (e) => {
      if (!langDropdown.contains(e.target)) {
        langDropdown.classList.remove('is-open');
        langBtn.setAttribute('aria-expanded', 'false');
      }
    });
  }

  document.querySelectorAll('[data-set-locale]').forEach((a) => {
    a.addEventListener('click', () => {
      try { localStorage.setItem('superray_preferred_locale', a.getAttribute('data-set-locale')); } catch (_) {}
    });
  });

  // 5. Staggered Apple-Spring Scroll Reveal
  const revealEls = document.querySelectorAll('[data-reveal]');
  if (revealEls.length > 0) {
    if (reducedMotion || !('IntersectionObserver' in window)) {
      revealEls.forEach((el) => el.classList.add('is-visible'));
    } else {
      const io = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            if (entry.isIntersecting) {
              entry.target.classList.add('is-visible');
              io.unobserve(entry.target);
            }
          });
        },
        { threshold: 0.1, rootMargin: '0px 0px -36px 0px' }
      );
      revealEls.forEach((el) => io.observe(el));
    }
  }

  // 6. Subtle 3D Hardware Specular Tilt on Device Frames & Cursor Spotlight on Bento Cards
  if (!reducedMotion) {
    document.querySelectorAll('.bezel-iphone, .bezel-ipad').forEach((bezel) => {
      bezel.addEventListener('mousemove', (e) => {
        const r = bezel.getBoundingClientRect();
        if (r.width <= 0 || r.height <= 0) return;
        const nx = (e.clientX - r.left) / r.width - 0.5;
        const ny = (e.clientY - r.top) / r.height - 0.5;
        const rx = (-ny * 3.8).toFixed(2);
        const ry = (nx * 3.8).toFixed(2);
        bezel.style.transform = `perspective(1100px) rotateX(${rx}deg) rotateY(${ry}deg) translateY(-2px)`;
      });
      bezel.addEventListener('mouseleave', () => {
        bezel.style.transform = '';
      });
    });

    document.querySelectorAll('.spotlight-card').forEach((card) => {
      card.addEventListener('mousemove', (e) => {
        const r = card.getBoundingClientRect();
        card.style.setProperty('--mx', `${(e.clientX - r.left).toFixed(0)}px`);
        card.style.setProperty('--my', `${(e.clientY - r.top).toFixed(0)}px`);
      });
    });
  }

  // 7. Smooth Cross-Dissolve Real Screenshot Switcher on Homepage
  document.querySelectorAll('[data-shot-switcher]').forEach((wrap) => {
    const btns = wrap.querySelectorAll('[data-shot-target]');
    const panes = wrap.querySelectorAll('[data-shot-pane]');
    btns.forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-shot-target');
        btns.forEach((b) => b.classList.toggle('is-active', b === btn));
        panes.forEach((p) => p.classList.toggle('is-active', p.getAttribute('data-shot-pane') === key));
      });
    });
  });

  // 8. Generic Tabbed Workbenches (Topology, 19-Protocol Explorer, Rule Code Studio)
  document.querySelectorAll('[data-tab-group]').forEach((group) => {
    const groupName = group.getAttribute('data-tab-group');
    const triggers = group.querySelectorAll('[data-tab-target]');
    const panes = document.querySelectorAll(`[data-tab-pane-group="${groupName}"]`);
    triggers.forEach((btn) => {
      btn.addEventListener('click', () => {
        const target = btn.getAttribute('data-tab-target');
        triggers.forEach((b) => b.classList.toggle('is-active', b === btn));
        panes.forEach((p) => p.classList.toggle('is-active', p.getAttribute('data-tab-pane') === target));
        drawAllWaveforms();
      });
    });
  });

  // 9. Interactive Split-Routing Simulator (/routing/)
  const routingSim = document.getElementById('routing-simulator');
  if (routingSim) {
    let policy = 'bypass-selected';
    let lanEnabled = true;
    let adblockEnabled = true;

    function updateRoutingVerdicts() {
      const selectedCodes = new Set(
        Array.from(routingSim.querySelectorAll('.country-toggle-chip.is-selected')).map((el) =>
          el.getAttribute('data-country')
        )
      );
      const labelDirect = routingSim.getAttribute('data-verdict-direct') || 'Direct';
      const labelProxy = routingSim.getAttribute('data-verdict-proxy') || 'Tunnel';
      const labelBlocked = routingSim.getAttribute('data-verdict-blocked') || 'Blocked';

      routingSim.querySelectorAll('[data-sample-dest]').forEach((row) => {
        const kind = row.getAttribute('data-dest-kind');
        const cc = row.getAttribute('data-dest-cc');
        const badge = row.querySelector('.route-verdict');
        if (!badge) return;

        if (kind === 'lan') {
          badge.className = 'route-verdict ' + (lanEnabled ? 'direct' : 'proxy');
          badge.textContent = lanEnabled ? 'LAN · ' + labelDirect : labelProxy;
        } else if (kind === 'ad') {
          badge.className = 'route-verdict ' + (adblockEnabled ? 'blocked' : 'direct');
          badge.textContent = adblockEnabled ? labelBlocked : labelDirect;
        } else {
          const inSet = selectedCodes.has(cc);
          const isDirect = policy === 'bypass-selected' ? inSet : !inSet;
          badge.className = 'route-verdict ' + (isDirect ? 'direct' : 'proxy');
          badge.textContent = isDirect ? labelDirect : labelProxy;
        }
      });
    }

    routingSim.querySelectorAll('.country-toggle-chip').forEach((chip) => {
      chip.addEventListener('click', () => {
        chip.classList.toggle('is-selected');
        updateRoutingVerdicts();
      });
    });

    routingSim.querySelectorAll('[data-policy-btn]').forEach((btn) => {
      btn.addEventListener('click', () => {
        policy = btn.getAttribute('data-policy-btn');
        routingSim.querySelectorAll('[data-policy-btn]').forEach((b) => b.classList.toggle('is-active', b === btn));
        updateRoutingVerdicts();
      });
    });

    const adoptBtn = routingSim.querySelector('[data-adopt-recommend]');
    if (adoptBtn) {
      adoptBtn.addEventListener('click', () => {
        const cnChip = routingSim.querySelector('[data-country="cn"]');
        if (cnChip) cnChip.classList.add('is-selected');
        adoptBtn.textContent = '✓';
        updateRoutingVerdicts();
      });
    }

    routingSim.querySelectorAll('[data-sim-switch]').forEach((sw) => {
      sw.addEventListener('click', () => {
        const on = sw.getAttribute('aria-checked') !== 'true';
        sw.setAttribute('aria-checked', String(on));
        const key = sw.getAttribute('data-sim-switch');
        if (key === 'lan') lanEnabled = on;
        if (key === 'adblock') adblockEnabled = on;
        updateRoutingVerdicts();
      });
    });

    updateRoutingVerdicts();
  }

  document.querySelectorAll('.ios-switch[data-standalone-switch]').forEach((sw) => {
    sw.addEventListener('click', () => {
      const on = sw.getAttribute('aria-checked') !== 'true';
      sw.setAttribute('aria-checked', String(on));
    });
  });

  // 10. macOS Per-App Global VPN Switchboard (/macos/)
  const perAppBoard = document.getElementById('per-app-board');
  if (perAppBoard) {
    function syncSocketTable() {
      let count = 0;
      perAppBoard.querySelectorAll('[data-mac-app-switch]').forEach((sw) => {
        const appId = sw.getAttribute('data-mac-app-switch');
        const on = sw.getAttribute('aria-checked') === 'true';
        if (on) count++;
        const line = perAppBoard.querySelector(`[data-socket-app="${appId}"]`);
        if (line) {
          line.classList.toggle('is-tun', on);
          line.classList.toggle('is-direct', !on);
          const tag = line.querySelector('[data-socket-route]');
          if (tag) tag.textContent = on ? 'utun3 → VLESS Tunnel' : 'en0 → Native Direct';
        }
      });
      const counter = perAppBoard.querySelector('[data-active-app-count]');
      if (counter) counter.textContent = String(count);
    }

    perAppBoard.querySelectorAll('[data-mac-app-switch]').forEach((sw) => {
      sw.addEventListener('click', () => {
        const on = sw.getAttribute('aria-checked') !== 'true';
        sw.setAttribute('aria-checked', String(on));
        syncSocketTable();
      });
    });
    syncSocketTable();
  }

  // 11. iOS 27 Icon Composer 6-Appearance Gallery (/download/)
  document.querySelectorAll('[data-icon-gallery]').forEach((gallery) => {
    const heroImg = gallery.querySelector('[data-pedestal-img]');
    const heroCaption = gallery.querySelector('[data-pedestal-caption]');
    gallery.querySelectorAll('[data-icon-src]').forEach((btn) => {
      btn.addEventListener('click', () => {
        gallery.querySelectorAll('[data-icon-src]').forEach((b) => b.classList.toggle('is-active', b === btn));
        if (heroImg) heroImg.src = btn.getAttribute('data-icon-src');
        if (heroCaption) heroCaption.textContent = btn.getAttribute('data-icon-label') || '';
      });
    });
  });

  // 12. Smooth Spline Waveform Canvas (/macos/)
  function drawWaveform(canvas) {
    if (!canvas) return;
    const rect = canvas.getBoundingClientRect();
    const w = Math.max(240, rect.width || 320);
    const h = Math.max(80, rect.height || 100);
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = w * dpr;
    canvas.height = h * dpr;
    const ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);

    const pts = [0.68, 0.56, 0.61, 0.42, 0.35, 0.46, 0.28, 0.22, 0.34, 0.19, 0.26, 0.21];
    const directPts = [0.84, 0.81, 0.85, 0.78, 0.82, 0.79, 0.83, 0.80, 0.84, 0.79, 0.82, 0.80];

    function plot(arr, stroke, fillTop) {
      ctx.beginPath();
      arr.forEach((v, idx) => {
        const x = (idx / (arr.length - 1)) * w;
        const y = v * h;
        if (idx === 0) ctx.moveTo(x, y);
        else {
          const px = ((idx - 1) / (arr.length - 1)) * w;
          const py = arr[idx - 1] * h;
          const cx = (px + x) / 2;
          ctx.bezierCurveTo(cx, py, cx, y, x, y);
        }
      });
      ctx.strokeStyle = stroke;
      ctx.lineWidth = 2;
      ctx.stroke();
      ctx.lineTo(w, h);
      ctx.lineTo(0, h);
      ctx.closePath();
      const grad = ctx.createLinearGradient(0, 0, 0, h);
      grad.addColorStop(0, fillTop);
      grad.addColorStop(1, 'rgba(6,111,240,0)');
      ctx.fillStyle = grad;
      ctx.fill();
    }

    plot(directPts, '#34C759', 'rgba(52,199,89,0.16)');
    plot(pts, '#4DA3FF', 'rgba(77,163,255,0.28)');
  }

  function drawAllWaveforms() {
    document.querySelectorAll('.sr-waveform-canvas').forEach(drawWaveform);
  }
  window.addEventListener('resize', drawAllWaveforms);
  setTimeout(drawAllWaveforms, 40);
})();
