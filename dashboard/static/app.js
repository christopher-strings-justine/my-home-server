// Official Google Material Design Icons (24x24 SVG paths)
const MATERIAL_ICONS = {
  hub: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M17 16l-4-4V8.82C14.16 8.4 15 7.3 15 6c0-1.66-1.34-3-3-3S9 4.34 9 6c0 1.3.84 2.4 2 2.82V12l-4 4H3v5h5v-3.05l4-4.2 4 4.2V21h5v-5h-4z"/></svg>',
  storage: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M2 20h20v-4H2v4zm2-3h2v2H4v-2zM2 4v4h20V4H2zm4 3H4V5h2v2zm-4 7h20v-4H2v4zm2-3h2v2H4v-2z"/></svg>',
  hard_drive: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M19 3H5c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2V5c0-1.1-.9-2-2-2zm0 16H5v-4h14v4zm0-6H5V5h14v8zm-2 3.5c0 .83-.67 1.5-1.5 1.5S14 17.33 14 16.5s.67-1.5 1.5-1.5 1.5.67 1.5 1.5z"/></svg>',
  dns: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M20 13H4c-.55 0-1 .45-1 1v6c0 .55.45 1 1 1h16c.55 0 1-.45 1-1v-6c0-.55-.45-1-1-1zM7 19c-1.1 0-2-.9-2-2s.9-2 2-2 2 .9 2 2-.9 2-2 2zM20 3H4c-.55 0-1 .45-1 1v6c0 .55.45 1 1 1h16c.55 0 1-.45 1-1V4c0-.55-.45-1-1-1zM7 9c-1.1 0-2-.9-2-2s.9-2 2-2 2 .9 2 2-.9 2-2 2z"/></svg>',
  movie: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M18 4l2 4h-3l-2-4h-2l2 4h-3l-2-4H8l2 4H7L5 4H4c-1.1 0-1.99.9-1.99 2L2 18c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V4h-4z"/></svg>',
  library_music: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M20 2H8c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zm-2 5h-3v5.5a2.5 2.5 0 0 1-5 0 2.5 2.5 0 0 1 2.5-2.5c.57 0 1.08.19 1.5.51V5h4v2zM4 6H2v14c0 1.1.9 2 2 2h14v-2H4V6z"/></svg>',
  router: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M20.2 5.9l.8-.8C19.6 3.7 17.8 3 16 3s-3.6.7-5 2.1l.8.8C13 4.8 14.5 4.2 16 4.2s3 .6 4.2 1.7zm-.9.8c-.9-.9-2.1-1.4-3.3-1.4s-2.4.5-3.3 1.4l.8.8c.7-.7 1.6-1 2.5-1 .9 0 1.8.3 2.5 1l.8-.8zM19 13h-2V9h-2v4H5c-1.1 0-2 .9-2 2v4c0 1.1.9 2 2 2h14c1.1 0 2-.9 2-2v-4c0-1.1-.9-2-2-2zM8 18H6v-2h2v2zm3.5 0h-2v-2h2v2zm3.5 0h-2v-2h2v2z"/></svg>',
  memory: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M15 9H9v6h6V9zm-2 4h-2v-2h2v2zm8-2V9h-2V7c0-1.1-.9-2-2-2h-2V3h-2v2h-2V3H9v2H7c-1.1 0-2 .9-2 2v2H3v2h2v2H3v2h2v2c0 1.1.9 2 2 2h2v2h2v-2h2v2h2v-2h2c1.1 0 2-.9 2-2v-2h2v-2h-2v-2h2zm-4 6H7V7h10v10z"/></svg>',
  speed: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M20.38 8.57l-1.23 1.85a8 8 0 0 1-.22 7.58H5.07A8 8 0 0 1 15.58 6.85l1.85-1.23A10 10 0 0 0 3.35 19a2 2 0 0 0 1.72 1h13.85a2 2 0 0 0 1.74-1 10 10 0 0 0-.27-10.44zm-9.79 6.84a2 2 0 0 0 2.83 0l5.66-8.49-8.49 5.66a2 2 0 0 0 0 2.83z"/></svg>',
  network_check: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M15.9 5c-.17 0-.32.09-.41.23l-.07.15-5.18 11.65c-.16.29-.26.61-.26.96 0 1.11.9 2.01 2.01 2.01.96 0 1.77-.68 1.96-1.59l.01-.03L16.4 5.5c0-.28-.22-.5-.5-.5zM1 9l2 2c2.88-2.88 6.79-4.08 10.53-3.62l1.19-2.68C9.89 3.84 4.74 5.27 1 9zm20 2l2-2c-1.64-1.64-3.55-2.82-5.59-3.57l-.53 2.82c1.5.62 2.9 1.53 4.12 2.75zm-4 4l2-2c-.8-.8-1.7-1.42-2.66-1.89l-.55 2.92c.42.27.83.59 1.21.97zM5 13l2 2c1.13-1.13 2.56-1.79 4.03-2l1.28-2.88c-2.63-.08-5.3.87-7.31 2.88z"/></svg>',
  open_in_new: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M19 19H5V5h7V3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14c1.1 0 2-.9 2-2v-7h-2v7zM14 3v2h3.59l-9.83 9.83 1.41 1.41L19 6.41V10h2V3h-7z"/></svg>',
  refresh: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M17.65 6.35A7.958 7.958 0 0 0 12 4c-4.42 0-7.99 3.58-7.99 8s3.57 8 7.99 8c3.73 0 6.84-2.55 7.73-6h-2.08A5.99 5.99 0 0 1 12 18c-3.31 0-6-2.69-6-6s2.69-6 6-6c1.66 0 3.14.69 4.22 1.78L13 11h7V4l-2.35 2.35z"/></svg>',
  check_circle: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-2 15l-5-5 1.41-1.41L10 14.17l7.59-7.59L19 8l-9 9z"/></svg>',
  warning: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M1 21h22L12 2 1 21zm12-3h-2v-2h2v2zm0-4h-2v-4h2v4z"/></svg>',
  error: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 15h-2v-2h2v2zm0-4h-2V7h2v6z"/></svg>',
  schedule: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z"/></svg>',
  apps: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M4 8h4V4H4v4zm6 12h4v-4h-4v4zm-6 0h4v-4H4v4zm0-6h4v-4H4v4zm6 0h4v-4h-4v4zm6-10v4h4V4h-4zm-6 4h4V4h-4v4zm6 6h4v-4h-4v4zm0 6h4v-4h-4v4z"/></svg>',
  search: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M15.5 14h-.79l-.28-.27A6.471 6.471 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/></svg>',
  pause: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 19h4V5H6v14zm8-14v14h4V5h-4z"/></svg>',
  play_arrow: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l11-7z"/></svg>',
  stop: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 6h12v12H6z"/></svg>',
  restart_alt: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 5V1L7 6l5 5V7c3.31 0 6 2.69 6 6s-2.69 6-6 6-6-2.69-6-6H4c0 4.42 3.58 8 8 8s8-3.58 8-8-3.58-8-8-8z"/></svg>',
  content_copy: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M16 1H4c-1.1 0-2 .9-2 2v14h2V3h12V1zm3 4H8c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2V7c0-1.1-.9-2-2-2zm0 16H8V7h11v14z"/></svg>',
  check: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg>',
  help: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm1 17h-2v-2h2v2zm2.07-7.75l-.9.92C13.45 12.9 13 13.5 13 15h-2v-.5c0-1.1.45-2.1 1.17-2.83l1.24-1.26c.37-.36.59-.86.59-1.41 0-1.1-.9-2-2-2s-2 .9-2 2H8c0-2.21 1.79-4 4-4s4 1.79 4 4c0 .88-.36 1.68-.93 2.25z"/></svg>',
  light_mode: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 7c-2.76 0-5 2.24-5 5s2.24 5 5 5 5-2.24 5-5-2.24-5-5-5zM2 13h2c.55 0 1-.45 1-1s-.45-1-1-1H2c-.55 0-1 .45-1 1s.45 1 1 1zm18 0h2c.55 0 1-.45 1-1s-.45-1-1-1h-2c-.55 0-1 .45-1 1s.45 1 1 1zM11 2v2c0 .55.45 1 1 1s1-.45 1-1V2c0-.55-.45-1-1-1s-1 .45-1 1zm0 18v2c0 .55.45 1 1 1s1-.45 1-1v-2c0-.55-.45-1-1-1s-1 .45-1 1zM5.99 4.58a.996.996 0 0 0-1.41 0 .996.996 0 0 0 0 1.41l1.06 1.06c.39.39 1.03.39 1.41 0s.39-1.03 0-1.41L5.99 4.58zm12.37 12.37a.996.996 0 0 0-1.41 0 .996.996 0 0 0 0 1.41l1.06 1.06c.39.39 1.03.39 1.41 0a.996.996 0 0 0 0-1.41l-1.06-1.06zm1.06-10.96a.996.996 0 0 0 0-1.41.996.996 0 0 0-1.41 0l-1.06 1.06c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06zM7.05 18.36a.996.996 0 0 0 0-1.41.996.996 0 0 0-1.41 0l-1.06 1.06c-.39.39-.39 1.03 0 1.41s1.03.39 1.41 0l1.06-1.06z"/></svg>',
  dark_mode: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 3a9 9 0 1 0 9 9c0-.46-.04-.92-.1-1.36a5.389 5.389 0 0 1-4.4 2.26 5.403 5.403 0 0 1-3.14-9.8c-.44-.06-.9-.1-1.36-.1z"/></svg>'
};

const FRIENDLY_LABELS = {
  dionysus: { subtitle: "Movies & Shows", tone: "tone-media" },
  medusa: { subtitle: "Music Streaming", tone: "tone-music" },
  pihole: { subtitle: "Ad Blocker & DNS", tone: "tone-dns" },
  "net-butler": { subtitle: "Web Addresses & Proxy", tone: "tone-proxy" },
  scrutiny: { subtitle: "Disk Health Monitor", tone: "tone-storage" }
};

let lastData = null;
let autoRefreshPaused = false;
let filterQuery = "";

function iconHtml(name) {
  return MATERIAL_ICONS[name] || MATERIAL_ICONS.apps;
}

function escapeHtml(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function formatBytes(bytes) {
  const num = Number(bytes || 0);
  if (!Number.isFinite(num) || num <= 0) return "0 B";
  const units = ["B", "KB", "MB", "GB", "TB", "PB"];
  const idx = Math.min(units.length - 1, Math.floor(Math.log(num) / Math.log(1024)));
  const val = num / Math.pow(1024, idx);
  return `${val >= 100 ? val.toFixed(0) : val.toFixed(1)} ${units[idx]}`;
}

function formatUptime(seconds) {
  const s = Math.max(0, Number(seconds || 0));
  const days = Math.floor(s / 86400);
  const hours = Math.floor((s % 86400) / 3600);
  const mins = Math.floor((s % 3600) / 60);
  if (days > 0) return `${days}d ${hours}h`;
  if (hours > 0) return `${hours}h ${mins}m`;
  return `${mins}m`;
}

function resolveServiceHref(service, data) {
  const host = window.location.hostname;
  if (data.use_caddy && data.domain && host === `home.${data.domain}`) {
    return service.caddy_href || service.href || "#";
  }
  if (service.host_port) {
    const path = service.settings_path || "/";
    return `http://${host}:${service.host_port}${path}`;
  }
  return service.href || "#";
}

function getServicePriority(svc) {
  const docker = svc.docker || {};
  const probe = svc.probe || {};
  const state = docker.state || "unknown";
  const health = docker.health || "unknown";

  if (state !== "running" || health === "unhealthy" || !probe.reachable) {
    return 0;
  }
  if (health === "starting") {
    return 1;
  }
  return 2;
}

function getDockerBadge(svc) {
  const docker = svc.docker || {};
  const probe = svc.probe || {};
  const state = docker.state || "unknown";
  const health = docker.health || "unknown";

  if (state === "running" && (health === "healthy" || health === "none" || health === "unknown")) {
    if (!probe.reachable) {
      return { cls: "warn", icon: "warning", text: "Not Responding" };
    }
    return { cls: "ok", icon: "check_circle", text: health === "healthy" ? "Healthy" : "Running" };
  }
  if (state === "running" && health === "starting") {
    return { cls: "warn", icon: "warning", text: "Starting" };
  }
  if (state === "exited" || state === "dead") {
    return { cls: "err", icon: "error", text: "Stopped" };
  }
  if (state === "unavailable" || state === "not_found") {
    return { cls: "err", icon: "error", text: state === "not_found" ? "Not Created" : "Docker Error" };
  }
  return { cls: "err", icon: "error", text: state };
}

function applyTheme(theme) {
  const next = theme === "dark" ? "dark" : "light";
  document.documentElement.setAttribute("data-theme", next);
  try {
    localStorage.setItem("mhs-theme", next);
  } catch (_) {}
  const iconEl = document.getElementById("theme-icon");
  const labelEl = document.getElementById("theme-label");
  if (iconEl) iconEl.innerHTML = iconHtml(next === "light" ? "light_mode" : "dark_mode");
  if (labelEl) labelEl.textContent = next === "light" ? "Light" : "Dark";
}

function initStaticIcons() {
  document.getElementById("brand-icon").innerHTML = iconHtml("hub");
  document.getElementById("refresh-icon").innerHTML = iconHtml("refresh");
  document.getElementById("pause-icon").innerHTML = iconHtml("pause");
  document.getElementById("guide-icon").innerHTML = iconHtml("help");
  document.getElementById("stop-all-icon").innerHTML = iconHtml("stop");
  document.getElementById("updated-pill-icon").innerHTML = iconHtml("schedule");
  document.getElementById("storage-section-icon").innerHTML = iconHtml("storage");
  document.getElementById("services-section-icon").innerHTML = iconHtml("apps");
  document.getElementById("search-icon").innerHTML = iconHtml("search");
  let savedTheme = "light";
  try {
    savedTheme = localStorage.getItem("mhs-theme") || "light";
  } catch (_) {}
  applyTheme(savedTheme);
}

function renderOverviewStrip(data) {
  const services = data.services || [];
  const disks = data.disks || [];
  const runningCount = services.filter((s) => (s.docker && s.docker.state) === "running").length;
  const reachableCount = services.filter((s) => s.probe && s.probe.reachable).length;
  const healthyDisks = disks.filter((d) => d.available && Number(d.used_percent || 0) < 90).length;
  const attentionCount = services.filter((s) => getServicePriority(s) === 0).length;

  const heroHeadline = document.getElementById("hero-headline");
  const heroSubtext = document.getElementById("hero-subtext");
  if (services.length === 0) {
    heroHeadline.textContent = "Welcome to your Home Server";
    heroSubtext.textContent = "No apps are installed yet. Run ./install.sh to add Jellyfin, Navidrome, or Pi-hole.";
  } else if (attentionCount === 0) {
    heroHeadline.textContent = `All ${services.length} apps are running smoothly`;
    heroSubtext.textContent = "Everything is healthy and ready to use on this computer or over your home Wi-Fi.";
  } else {
    heroHeadline.textContent = `${attentionCount} app${attentionCount > 1 ? "s" : ""} need attention`;
    heroSubtext.textContent = "Stopped or unreachable apps are placed first below so you can start or restart them in one click.";
  }

  const strip = document.getElementById("overview-strip");
  strip.innerHTML = [
    {
      label: "Overall Health",
      value: attentionCount === 0 ? "All Good" : `${attentionCount} Attention`,
      icon: attentionCount === 0 ? "check_circle" : "warning",
      cls: attentionCount === 0 ? "ok" : "err"
    },
    {
      label: "Apps Running",
      value: `${runningCount} / ${services.length}`,
      icon: "apps",
      cls: runningCount === services.length ? "ok" : "warn"
    },
    {
      label: "Reachable",
      value: `${reachableCount} / ${services.length}`,
      icon: "network_check",
      cls: reachableCount === services.length ? "ok" : "warn"
    },
    {
      label: "Storage Drives",
      value: `${healthyDisks} / ${disks.length} OK`,
      icon: "hard_drive",
      cls: healthyDisks === disks.length ? "ok" : "warn"
    }
  ]
    .map(
      (k) => `
      <div class="kpi-card">
        <div>
          <div class="kpi-label">${escapeHtml(k.label)}</div>
          <div class="kpi-value">${escapeHtml(k.value)}</div>
        </div>
        <span class="kpi-icon ${k.cls}" aria-hidden="true">${iconHtml(k.icon)}</span>
      </div>
    `
    )
    .join("");
}

function renderSystemAndDisks(data) {
  const sys = data.system || {};
  const sysSummary = document.getElementById("system-summary");
  sysSummary.innerHTML = [
    `<span class="sys-chip"><span class="inline-icon">${iconHtml("speed")}</span>Load <strong>${escapeHtml(sys.load_1m ?? 0)}</strong></span>`,
    `<span class="sys-chip"><span class="inline-icon">${iconHtml("memory")}</span>RAM <strong>${escapeHtml(formatBytes(sys.mem_used_bytes))} / ${escapeHtml(formatBytes(sys.mem_total_bytes))} (${escapeHtml(sys.mem_percent ?? 0)}%)</strong></span>`,
    `<span class="sys-chip"><span class="inline-icon">${iconHtml("schedule")}</span>Uptime <strong>${escapeHtml(formatUptime(sys.uptime_seconds))}</strong></span>`
  ].join("");

  const diskGrid = document.getElementById("disk-grid");
  const disks = data.disks || [];
  if (disks.length === 0) {
    diskGrid.innerHTML = '<div class="empty-state">No storage drives configured.</div>';
    return;
  }

  diskGrid.innerHTML = disks
    .map((d) => {
      const pct = Number(d.used_percent || 0);
      const barClass = pct >= 90 ? "err" : pct >= 75 ? "warn" : "";
      const meta = d.available
        ? `<span>${escapeHtml(formatBytes(d.used_bytes))} / ${escapeHtml(formatBytes(d.total_bytes))}</span><span>${escapeHtml(formatBytes(d.free_bytes))} free</span>`
        : `<span>${escapeHtml(d.error || "Unavailable")}</span><span>Offline</span>`;

      return `
        <article class="disk-card" title="${escapeHtml(d.label || d.path)} (${escapeHtml(d.path)})">
          <div class="disk-top">
            <div class="disk-label">
              <span class="inline-icon">${iconHtml("hard_drive")}</span>
              <span class="disk-label-text">${escapeHtml(d.label || d.path)}</span>
            </div>
            <div class="disk-pct">${d.available ? `${escapeHtml(pct)}%` : "N/A"}</div>
          </div>
          <div class="progress-track">
            <div class="progress-bar ${barClass}" style="width: ${Math.min(100, Math.max(0, pct))}%"></div>
          </div>
          <div class="disk-meta">${meta}</div>
        </article>
      `;
    })
    .join("");
}

function renderServices(data) {
  const container = document.getElementById("service-groups");
  const hint = document.getElementById("services-hint");
  const allServices = (data.services || []).slice();

  allServices.sort((a, b) => {
    const diff = getServicePriority(a) - getServicePriority(b);
    if (diff !== 0) return diff;
    return String(a.name || "").localeCompare(String(b.name || ""));
  });

  const attentionCount = allServices.filter((s) => getServicePriority(s) === 0).length;
  hint.textContent = attentionCount > 0
    ? `${attentionCount} unhealthy/stopped shown first`
    : "All apps healthy";

  const q = filterQuery.trim().toLowerCase();
  const services = q
    ? allServices.filter((s) =>
        `${s.name} ${s.description} ${s.container_name} ${s.group}`.toLowerCase().includes(q)
      )
    : allServices;

  if (services.length === 0) {
    container.innerHTML = q
      ? `<div class="empty-state">No apps match "${escapeHtml(filterQuery)}".</div>`
      : '<div class="empty-state">No apps enabled yet. Run ./install.sh to add Jellyfin, Pi-hole, or Navidrome.</div>';
    return;
  }

  container.innerHTML = services
    .map((svc) => {
      const docker = svc.docker || {};
      const probe = svc.probe || {};
      const badge = getDockerBadge(svc);
      const priority = getServicePriority(svc);
      const href = resolveServiceHref(svc, data);
      const meta = FRIENDLY_LABELS[svc.id] || { subtitle: svc.description || svc.id, tone: "" };
      const cpuPct = Math.min(100, Math.max(0, Number(docker.cpu_percent || 0)));
      const memPct = Math.min(100, Math.max(0, Number(docker.mem_percent || 0)));
      const isRunning = docker.state === "running";
      const cname = svc.container_name || svc.id;
      const probeText = probe.reachable
        ? probe.latency_ms !== null && probe.latency_ms !== undefined
          ? `Online · ${probe.latency_ms}ms`
          : "Online"
        : probe.error
          ? "Offline"
          : "Offline";

      return `
        <article class="service-card ${priority === 0 ? "needs-attention" : ""}">
          <div class="service-head">
            <div class="service-identity">
              <span class="service-icon ${meta.tone}">${iconHtml(svc.icon || "apps")}</span>
              <div>
                <h3 class="service-name">${escapeHtml(svc.name)}</h3>
                <p class="service-desc">${escapeHtml(meta.subtitle)}</p>
              </div>
            </div>
            <span class="status-badge ${badge.cls}" title="${escapeHtml(docker.status_text || "")}">
              <span class="inline-icon">${iconHtml(badge.icon)}</span>
              <span>${escapeHtml(badge.text)}</span>
            </span>
          </div>

          <div class="metrics-grid">
            <div class="metric-box">
              <div class="metric-label">${iconHtml("speed")}<span>CPU</span></div>
              <div class="metric-value">${escapeHtml(cpuPct.toFixed(1))}%</div>
              <div class="mini-bar"><div class="mini-bar-fill" style="width: ${cpuPct}%"></div></div>
            </div>
            <div class="metric-box">
              <div class="metric-label">${iconHtml("memory")}<span>Memory</span></div>
              <div class="metric-value">${escapeHtml(formatBytes(docker.mem_used_bytes))}</div>
              <div class="mini-bar"><div class="mini-bar-fill" style="width: ${memPct}%"></div></div>
            </div>
            <div class="metric-box" title="${escapeHtml(probe.error || "")}">
              <div class="metric-label">${iconHtml("network_check")}<span>Network</span></div>
              <div class="metric-value">${escapeHtml(probeText)}</div>
              <div class="mini-bar"><div class="mini-bar-fill" style="width: ${probe.reachable ? 100 : 0}%"></div></div>
            </div>
          </div>

          <div class="service-footer">
            <div class="ctrl-group">
              ${
                isRunning
                  ? `<button class="btn-ctrl stop" type="button" data-container="${escapeHtml(cname)}" data-action="stop" title="Stop ${escapeHtml(svc.name)}" aria-label="Stop ${escapeHtml(svc.name)}">${iconHtml("stop")}</button>`
                  : `<button class="btn-ctrl start" type="button" data-container="${escapeHtml(cname)}" data-action="start" title="Start ${escapeHtml(svc.name)}" aria-label="Start ${escapeHtml(svc.name)}">${iconHtml("play_arrow")}</button>`
              }
              <button class="btn-ctrl" type="button" data-container="${escapeHtml(cname)}" data-action="restart" title="Restart ${escapeHtml(svc.name)}" aria-label="Restart ${escapeHtml(svc.name)}">${iconHtml("restart_alt")}</button>
              <button class="btn-ctrl" type="button" data-copy-url="${escapeHtml(href)}" title="Copy App Link" aria-label="Copy ${escapeHtml(svc.name)} URL">${iconHtml("content_copy")}</button>
            </div>
            <div class="card-actions">
              <a class="btn-open" href="${escapeHtml(href)}" target="_blank" rel="noopener noreferrer">
                <span>Open App</span>
                ${iconHtml("open_in_new")}
              </a>
            </div>
          </div>
        </article>
      `;
    })
    .join("");
}

async function controlContainer(cname, action, btn) {
  if (btn) btn.disabled = true;
  try {
    const resp = await fetch(`/api/containers/${encodeURIComponent(cname)}/${action}`, {
      method: "POST",
      headers: { "Content-Type": "application/json" }
    });
    if (!resp.ok) {
      const err = await resp.json().catch(() => ({}));
      alert(err.message || err.error || `Failed to ${action} ${cname}`);
    }
  } finally {
    if (btn) btn.disabled = false;
    await refreshStatus();
  }
}

async function refreshStatus() {
  const pill = document.getElementById("docker-pill");
  const pillIcon = document.getElementById("docker-pill-icon");
  const pillText = document.getElementById("docker-pill-text");
  const updatedText = document.getElementById("updated-text");

  try {
    const resp = await fetch("/api/status", { cache: "no-store" });
    if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
    const data = await resp.json();
    lastData = data;

    document.getElementById("page-title").textContent = data.title || "my-home-server";
    document.getElementById("host-subtitle").textContent = data.use_caddy
      ? `Home Server · ${data.domain}`
      : `Home Server · ${window.location.host}`;

    if (data.docker_available) {
      pill.className = "pill ok";
      pill.title = "Docker Engine connected";
      pillIcon.innerHTML = iconHtml("check_circle");
      pillText.textContent = "Docker Connected";
    } else {
      pill.className = "pill err";
      pill.title = data.docker_error || "Docker socket unavailable";
      pillIcon.innerHTML = iconHtml("error");
      pillText.textContent = "Docker Unavailable";
    }

    const now = new Date();
    updatedText.textContent = `Updated ${now.toLocaleTimeString()}`;

    renderOverviewStrip(data);
    renderSystemAndDisks(data);
    renderServices(data);
  } catch (err) {
    pill.className = "pill err";
    pillIcon.innerHTML = iconHtml("error");
    pillText.textContent = "API Error";
    updatedText.textContent = String(err.message || err);
  }
}

initStaticIcons();

document.getElementById("theme-btn").addEventListener("click", () => {
  const current = document.documentElement.getAttribute("data-theme") || "light";
  applyTheme(current === "light" ? "dark" : "light");
});

document.getElementById("refresh-btn").addEventListener("click", refreshStatus);

document.getElementById("stop-all-btn").addEventListener("click", async () => {
  if (!confirm("Stop all running child apps? (Your files and settings stay safe.)")) return;
  const btn = document.getElementById("stop-all-btn");
  btn.disabled = true;
  try {
    await fetch("/api/stack/stop", { method: "POST" });
  } finally {
    btn.disabled = false;
    await refreshStatus();
  }
});

document.getElementById("guide-btn").addEventListener("click", () => {
  const btn = document.getElementById("guide-btn");
  const guide = document.getElementById("beginner-guide");
  const open = guide.hasAttribute("hidden");
  if (open) {
    guide.removeAttribute("hidden");
  } else {
    guide.setAttribute("hidden", "");
  }
  btn.setAttribute("aria-expanded", String(open));
});

document.getElementById("pause-btn").addEventListener("click", () => {
  autoRefreshPaused = !autoRefreshPaused;
  const btn = document.getElementById("pause-btn");
  btn.setAttribute("aria-pressed", String(autoRefreshPaused));
  document.getElementById("pause-icon").innerHTML = iconHtml(autoRefreshPaused ? "play_arrow" : "pause");
  document.getElementById("pause-label").textContent = autoRefreshPaused ? "Paused" : "Live";
});

document.getElementById("service-filter").addEventListener("input", (e) => {
  filterQuery = e.target.value || "";
  if (lastData) renderServices(lastData);
});

document.getElementById("service-groups").addEventListener("click", async (e) => {
  const ctrlBtn = e.target.closest(".btn-ctrl[data-container]");
  if (ctrlBtn) {
    const cname = ctrlBtn.getAttribute("data-container");
    const action = ctrlBtn.getAttribute("data-action");
    if (cname && action) await controlContainer(cname, action, ctrlBtn);
    return;
  }

  const copyBtn = e.target.closest(".btn-ctrl[data-copy-url]");
  if (copyBtn) {
    const url = copyBtn.getAttribute("data-copy-url");
    if (!url) return;
    try {
      await navigator.clipboard.writeText(url);
      copyBtn.innerHTML = iconHtml("check");
      setTimeout(() => {
        copyBtn.innerHTML = iconHtml("content_copy");
      }, 1400);
    } catch (_) {}
  }
});

document.addEventListener("keydown", (e) => {
  if (e.key === "/" && document.activeElement?.tagName !== "INPUT") {
    e.preventDefault();
    document.getElementById("service-filter").focus();
  }
});

document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && !autoRefreshPaused) {
    refreshStatus();
  }
});

refreshStatus();
setInterval(() => {
  if (!autoRefreshPaused && document.visibilityState === "visible") {
    refreshStatus();
  }
}, 15000);
