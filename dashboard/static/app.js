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
  content_copy: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M16 1H4c-1.1 0-2 .9-2 2v14h2V3h12V1zm3 4H8c-1.1 0-2 .9-2 2v14c0 1.1.9 2 2 2h11c1.1 0 2-.9 2-2V7c0-1.1-.9-2-2-2zm0 16H8V7h11v14z"/></svg>',
  check: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41z"/></svg>'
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

function initStaticIcons() {
  document.getElementById("brand-icon").innerHTML = iconHtml("hub");
  document.getElementById("refresh-icon").innerHTML = iconHtml("refresh");
  document.getElementById("pause-icon").innerHTML = iconHtml("pause");
  document.getElementById("updated-pill-icon").innerHTML = iconHtml("schedule");
  document.getElementById("storage-section-icon").innerHTML = iconHtml("storage");
  document.getElementById("services-section-icon").innerHTML = iconHtml("apps");
  document.getElementById("search-icon").innerHTML = iconHtml("search");
}

function renderOverviewStrip(data) {
  const services = data.services || [];
  const disks = data.disks || [];
  const runningCount = services.filter((s) => (s.docker && s.docker.state) === "running").length;
  const reachableCount = services.filter((s) => s.probe && s.probe.reachable).length;
  const healthyDisks = disks.filter((d) => d.available && Number(d.used_percent || 0) < 90).length;

  const strip = document.getElementById("overview-strip");
  strip.innerHTML = [
    {
      label: "Containers Online",
      value: `${runningCount} / ${services.length}`,
      icon: runningCount === services.length ? "check_circle" : "warning",
      cls: runningCount === services.length ? "ok" : "warn"
    },
    {
      label: "Services Reachable",
      value: `${reachableCount} / ${services.length}`,
      icon: "network_check",
      cls: reachableCount === services.length ? "ok" : "warn"
    },
    {
      label: "Storage Mounts",
      value: `${healthyDisks} / ${disks.length}`,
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
        ? `<span>Used ${escapeHtml(formatBytes(d.used_bytes))} of ${escapeHtml(formatBytes(d.total_bytes))}</span><span>Free ${escapeHtml(formatBytes(d.free_bytes))}</span>`
        : `<span>${escapeHtml(d.error || "Unavailable")}</span><span>Offline</span>`;

      return `
        <article class="disk-card">
          <div class="disk-top">
            <div>
              <div class="disk-label">
                <span class="inline-icon">${iconHtml("hard_drive")}</span>
                <span>${escapeHtml(d.label || d.path)}</span>
              </div>
              <div class="disk-path">${escapeHtml(d.path)}</div>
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

function getDockerBadge(docker) {
  const state = (docker && docker.state) || "unknown";
  const health = (docker && docker.health) || "unknown";
  if (state === "running" && (health === "healthy" || health === "none" || health === "unknown")) {
    return { cls: "ok", icon: "check_circle", text: health === "healthy" ? "Healthy" : "Running" };
  }
  if (state === "running" && health === "starting") {
    return { cls: "warn", icon: "warning", text: "Starting" };
  }
  if (state === "unavailable" || state === "not_found") {
    return { cls: "warn", icon: "warning", text: state === "not_found" ? "Not Created" : "Socket Offline" };
  }
  return { cls: "err", icon: "error", text: state };
}

function renderServices(data) {
  const container = document.getElementById("service-groups");
  const allServices = data.services || [];
  const q = filterQuery.trim().toLowerCase();
  const services = q
    ? allServices.filter((s) =>
        `${s.name} ${s.description} ${s.container_name} ${s.group}`.toLowerCase().includes(q)
      )
    : allServices;

  if (services.length === 0) {
    container.innerHTML = q
      ? `<div class="empty-state">No services match "${escapeHtml(filterQuery)}".</div>`
      : '<div class="empty-state">No child services enabled. Run ./install.sh to configure services.</div>';
    return;
  }

  const groups = new Map();
  for (const svc of services) {
    const g = svc.group || "Services";
    if (!groups.has(g)) groups.set(g, []);
    groups.get(g).push(svc);
  }

  const blocks = [];
  for (const [groupName, items] of groups.entries()) {
    const cards = items
      .map((svc) => {
        const docker = svc.docker || {};
        const probe = svc.probe || {};
        const badge = getDockerBadge(docker);
        const href = resolveServiceHref(svc, data);
        const probeText = probe.reachable
          ? probe.latency_ms !== null && probe.latency_ms !== undefined
            ? `Online · ${probe.latency_ms} ms`
            : "Online"
          : probe.error
            ? "Unreachable"
            : "Offline";

        return `
          <article class="service-card">
            <div class="service-head">
              <div class="service-identity">
                <span class="service-icon">${iconHtml(svc.icon || "apps")}</span>
                <div>
                  <h3 class="service-name">${escapeHtml(svc.name)}</h3>
                  <p class="service-desc">${escapeHtml(svc.description || svc.id)}</p>
                </div>
              </div>
              <span class="status-badge ${badge.cls}">
                <span class="inline-icon">${iconHtml(badge.icon)}</span>
                <span>${escapeHtml(badge.text)}</span>
              </span>
            </div>

            <div class="metrics-grid">
              <div class="metric-box">
                <div class="metric-label">${iconHtml("speed")}<span>CPU</span></div>
                <div class="metric-value">${escapeHtml((docker.cpu_percent ?? 0).toFixed ? docker.cpu_percent.toFixed(1) : docker.cpu_percent ?? 0)}%</div>
              </div>
              <div class="metric-box">
                <div class="metric-label">${iconHtml("memory")}<span>Memory</span></div>
                <div class="metric-value">${escapeHtml(formatBytes(docker.mem_used_bytes))}</div>
              </div>
              <div class="metric-box" title="${escapeHtml(probe.error || "")}">
                <div class="metric-label">${iconHtml("network_check")}<span>Network</span></div>
                <div class="metric-value">${escapeHtml(probeText)}</div>
              </div>
            </div>

            <div class="service-footer">
              <span class="container-tag">${escapeHtml(svc.container_name || svc.id)}</span>
              <div class="card-actions">
                <button class="btn-copy" type="button" data-copy-url="${escapeHtml(href)}" title="Copy admin URL" aria-label="Copy ${escapeHtml(svc.name)} URL">
                  ${iconHtml("content_copy")}
                </button>
                <a class="btn-open" href="${escapeHtml(href)}" target="_blank" rel="noopener noreferrer">
                  <span>Open Admin</span>
                  ${iconHtml("open_in_new")}
                </a>
              </div>
            </div>
          </article>
        `;
      })
      .join("");

    blocks.push(`
      <div class="service-group">
        <h3 class="group-heading">${escapeHtml(groupName)}</h3>
        <div class="service-grid">${cards}</div>
      </div>
    `);
  }

  container.innerHTML = blocks.join("");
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
      ? `Control Center · ${data.domain}`
      : `Control Center · ${window.location.host}`;

    if (data.docker_available) {
      pill.className = "pill ok";
      pillIcon.innerHTML = iconHtml("check_circle");
      pillText.textContent = "Docker Connected";
    } else {
      pill.className = "pill err";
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

document.getElementById("refresh-btn").addEventListener("click", refreshStatus);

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
  const btn = e.target.closest(".btn-copy");
  if (!btn) return;
  const url = btn.getAttribute("data-copy-url");
  if (!url) return;
  try {
    await navigator.clipboard.writeText(url);
    btn.innerHTML = iconHtml("check");
    setTimeout(() => {
      btn.innerHTML = iconHtml("content_copy");
    }, 1400);
  } catch (_) {
    // Clipboard unavailable on insecure context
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
