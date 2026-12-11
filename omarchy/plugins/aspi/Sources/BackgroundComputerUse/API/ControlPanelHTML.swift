import Foundation

enum ControlPanelHTML {
    static func page() -> String {
        #"""
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Aspi Control</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Nunito:wght@400;500;600;700;800;900&family=Nunito+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
  <style>
    :root {
      color-scheme: light;
      --black: #f7f4ef;
      --surface: #ffffff;
      --surface-raised: #fff7f0;
      --surface-soft: #fbfaf8;
      --border: #eadfd4;
      --border-visible: #d8cabe;
      --text-disabled: #a79b91;
      --text-secondary: #746a61;
      --text-primary: #1d1b1a;
      --text-display: #121111;
      --accent: #ff6a00;
      --accent-strong: #e95f00;
      --accent-subtle: rgba(255, 106, 0, 0.12);
      --ok: #2f8f55;
      --warn: #9f7425;
      --error: #c84f00;
      --shadow: 0 16px 38px rgba(62, 45, 31, 0.08);
    }

    * { box-sizing: border-box; }

    html {
      background: var(--black);
    }

    body {
      margin: 0;
      min-height: 100vh;
      background: var(--black);
      color: var(--text-primary);
      font: 16px/1.5 "Nunito Sans", "Nunito", -apple-system, BlinkMacSystemFont, sans-serif;
      -webkit-font-smoothing: antialiased;
      text-size-adjust: 100%;
    }

    header {
      display: flex;
      position: sticky;
      top: 0;
      z-index: 10;
      align-items: flex-start;
      justify-content: space-between;
      flex-direction: column;
      gap: 8px;
      padding: 14px 16px;
      padding-top: max(14px, env(safe-area-inset-top));
      border-bottom: 1px solid var(--border);
      background: rgba(247, 244, 239, 0.94);
      backdrop-filter: blur(18px);
    }

    h1 {
      margin: 0;
      color: var(--text-display);
      font-family: "Nunito", "Nunito Sans", -apple-system, BlinkMacSystemFont, sans-serif;
      font-size: 34px;
      font-weight: 900;
      line-height: 0.95;
      letter-spacing: 0;
    }

    .brand {
      display: inline-flex;
      align-items: center;
      gap: 10px;
      min-width: 0;
    }

    .brand-logo {
      width: 42px;
      height: 42px;
      border-radius: 12px;
      object-fit: contain;
      box-shadow: 0 8px 20px rgba(255, 106, 0, 0.16);
    }

    main {
      display: flex;
      flex-direction: column;
      min-height: calc(100vh - 75px);
    }

    aside {
      order: 2;
      border-top: 1px solid var(--border);
      background: var(--surface-soft);
      overflow: auto;
    }

    section {
      order: 1;
      min-width: 0;
    }

    .toolbar {
      display: flex;
      align-items: center;
      gap: 8px;
      padding: 14px 16px;
      border-bottom: 1px solid var(--border);
    }

    button {
      border: 1px solid var(--border-visible);
      border-radius: 14px;
      background: var(--surface);
      color: var(--text-primary);
      min-height: 48px;
      padding: 0 16px;
      font: 800 14px/1 "Nunito", "Nunito Sans", sans-serif;
      letter-spacing: 0;
      cursor: pointer;
      touch-action: manipulation;
      box-shadow: 0 1px 0 rgba(18, 17, 17, 0.04);
      transition: border-color 180ms ease-out, color 180ms ease-out, background-color 180ms ease-out, box-shadow 180ms ease-out, transform 180ms ease-out;
    }

    button:hover {
      border-color: var(--accent);
      color: var(--text-display);
      box-shadow: 0 8px 20px rgba(255, 106, 0, 0.12);
    }
    button:active { transform: translateY(1px); }
    button:disabled { cursor: default; opacity: 0.4; }

    button:not(:disabled):active { transform: scale(0.96); }

    .primary {
      background: var(--accent);
      border-color: var(--accent);
      color: #ffffff;
    }

    .primary:hover {
      background: var(--accent-strong);
      border-color: var(--accent-strong);
      color: #ffffff;
    }

    .status {
      color: var(--text-secondary);
      font: 700 13px/1.4 "Nunito Sans", sans-serif;
      letter-spacing: 0;
      width: 100%;
      overflow: hidden;
      text-overflow: ellipsis;
    }

    .status.ok { color: var(--ok); }
    .status.warn { color: var(--warn); }
    .status.error { color: var(--error); }

    .mobile-remote {
      display: none;
    }

    .mobile-remote-shell {
      display: grid;
      gap: 14px;
      min-height: calc(100svh - 84px);
      padding: 16px;
      padding-bottom: max(18px, env(safe-area-inset-bottom));
      background: var(--black);
    }

    .mobile-remote-card {
      display: grid;
      gap: 16px;
      align-content: start;
      border-radius: 26px;
      padding: 18px;
      background: var(--surface);
      box-shadow:
        0 1px 0 rgba(18, 17, 17, 0.04),
        0 18px 42px rgba(62, 45, 31, 0.10);
    }

    .mobile-remote-brand {
      display: flex;
      align-items: center;
      gap: 12px;
      min-width: 0;
    }

    .mobile-remote-logo {
      width: 48px;
      height: 48px;
      border-radius: 15px;
      object-fit: contain;
      box-shadow:
        0 0 0 1px rgba(0, 0, 0, 0.1),
        0 10px 24px rgba(255, 106, 0, 0.18);
    }

    .mobile-eyebrow {
      color: var(--accent-strong);
      font: 900 12px/1.2 "Nunito", "Nunito Sans", sans-serif;
      letter-spacing: 0;
      text-transform: uppercase;
    }

    .mobile-remote-title {
      margin: 0;
      color: var(--text-display);
      font-family: "Nunito", "Nunito Sans", -apple-system, BlinkMacSystemFont, sans-serif;
      font-size: 38px;
      font-weight: 900;
      line-height: 0.98;
      letter-spacing: 0;
      text-wrap: balance;
    }

    .mobile-remote-form {
      display: grid;
      gap: 12px;
    }

    .mobile-command-row {
      display: grid;
      grid-template-columns: minmax(0, 1fr) auto;
      gap: 10px;
    }

    .mobile-command-row input {
      min-height: 58px;
      border-radius: 18px;
      padding: 0 18px;
      font-size: 17px;
      font-weight: 800;
      box-shadow: inset 0 1px 0 rgba(18, 17, 17, 0.03);
    }

    .mobile-send-button {
      min-width: 74px;
      min-height: 58px;
      border-radius: 18px;
      font-size: 16px;
    }

    .mobile-dictate-button {
      display: grid;
      grid-template-columns: auto minmax(0, 1fr);
      align-items: center;
      gap: 14px;
      width: 100%;
      min-height: 124px;
      border-radius: 24px;
      padding: 18px;
      text-align: left;
      background: var(--accent);
      border-color: var(--accent);
      color: #ffffff;
      box-shadow:
        0 1px 0 rgba(255, 255, 255, 0.24) inset,
        0 18px 36px rgba(255, 106, 0, 0.28);
    }

    .mobile-dictate-button:hover {
      background: var(--accent-strong);
      border-color: var(--accent-strong);
      color: #ffffff;
    }

    .mobile-dictate-button.is-listening {
      background: var(--text-display);
      border-color: var(--text-display);
      box-shadow: 0 18px 36px rgba(18, 17, 17, 0.20);
    }

    .mobile-mic-icon {
      display: grid;
      place-items: center;
      width: 62px;
      height: 62px;
      border-radius: 18px;
      background: rgba(255, 255, 255, 0.18);
      color: #ffffff;
    }

    .mobile-mic-icon svg {
      width: 30px;
      height: 30px;
      stroke: currentColor;
    }

    .mobile-dictate-copy {
      display: grid;
      gap: 4px;
      min-width: 0;
    }

    .mobile-dictate-title {
      color: #ffffff;
      font: 900 24px/1 "Nunito", "Nunito Sans", sans-serif;
      letter-spacing: 0;
    }

    .mobile-dictate-meta {
      color: rgba(255, 255, 255, 0.78);
      font: 800 13px/1.35 "Nunito Sans", sans-serif;
      letter-spacing: 0;
      white-space: normal;
      text-wrap: pretty;
    }

    .mobile-remote-status {
      display: flex;
      align-items: center;
      gap: 10px;
      min-height: 54px;
      border-radius: 20px;
      padding: 12px 14px;
      background: var(--surface-soft);
      color: var(--text-secondary);
      font: 800 14px/1.35 "Nunito Sans", sans-serif;
      letter-spacing: 0;
      box-shadow: 0 0 0 1px rgba(234, 223, 212, 0.86) inset;
      overflow-wrap: anywhere;
    }

    .mobile-remote-status::before {
      content: "";
      flex: 0 0 auto;
      width: 9px;
      height: 9px;
      border-radius: 50%;
      background: var(--text-disabled);
      box-shadow: 0 0 0 4px rgba(167, 155, 145, 0.14);
    }

    .mobile-remote-status.ok::before {
      background: var(--ok);
      box-shadow: 0 0 0 4px rgba(47, 143, 85, 0.14);
    }

    .mobile-remote-status.warn::before {
      background: var(--warn);
      box-shadow: 0 0 0 4px rgba(159, 116, 37, 0.14);
    }

    .mobile-remote-status.error::before {
      background: var(--error);
      box-shadow: 0 0 0 4px rgba(200, 79, 0, 0.14);
    }

    .mobile-advanced-toggle {
      justify-self: center;
      min-height: 46px;
      border-radius: 999px;
      border-color: rgba(255, 106, 0, 0.18);
      background: rgba(255, 106, 0, 0.08);
      color: var(--accent-strong);
      box-shadow: none;
    }

    .app-list, .window-list {
      display: grid;
      gap: 0;
      background: var(--surface);
    }

    .app-row, .window-row {
      display: grid;
      gap: 4px;
      width: 100%;
      border: 0;
      border-radius: 0;
      border-bottom: 1px solid var(--border);
      background: var(--surface);
      text-align: left;
      padding: 14px 16px;
      min-height: 60px;
      text-transform: none;
      letter-spacing: 0;
    }

    .app-row[aria-selected="true"], .window-row[aria-selected="true"] {
      box-shadow: inset 4px 0 0 var(--accent);
      background: var(--surface-raised);
    }

    .title {
      color: var(--text-primary);
      font-family: "Nunito", "Nunito Sans", sans-serif;
      font-weight: 900;
      font-size: 17px;
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
    }

    .meta {
      color: var(--text-secondary);
      font: 700 13px/1.4 "Nunito Sans", sans-serif;
      letter-spacing: 0;
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
      font-variant-numeric: tabular-nums;
    }

    .detail {
      display: grid;
      gap: 24px;
      padding: 14px;
      padding-bottom: max(18px, env(safe-area-inset-bottom));
      max-width: 980px;
    }

    .detail-head {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      min-height: 38px;
    }

    .window-list {
      border: 1px solid var(--border);
      border-radius: 16px;
      overflow: hidden;
      box-shadow: var(--shadow);
    }

    .empty {
      padding: 48px 16px;
      color: var(--text-disabled);
      text-align: center;
      font: 800 14px/1.4 "Nunito", "Nunito Sans", sans-serif;
      letter-spacing: 0;
    }

    .window-actions {
      display: flex;
      align-items: center;
      gap: 8px;
      justify-content: flex-start;
    }

    .agent {
      display: grid;
      gap: 16px;
      border: 1px solid var(--border);
      border-radius: 18px;
      padding: 16px;
      background: var(--surface);
      box-shadow: var(--shadow);
    }

    .agent-head {
      display: grid;
      grid-template-columns: 1fr;
      gap: 12px;
    }

    .agent-title {
      min-width: 0;
    }

    .agent-controls {
      display: grid;
      grid-template-columns: repeat(2, minmax(0, 1fr));
      gap: 8px;
    }

    .agent-controls label,
    .agent-controls button {
      width: 100%;
    }

    .agent-form {
      display: grid;
      grid-template-columns: 1fr;
      gap: 8px;
    }

    input {
      width: 100%;
      min-height: 52px;
      border: 1px solid var(--border-visible);
      border-radius: 14px;
      background: #ffffff;
      color: var(--text-primary);
      padding: 0 16px;
      font: 700 16px/1.4 "Nunito Sans", sans-serif;
    }

    input:focus {
      outline: 1px solid var(--accent);
      border-color: var(--accent);
    }

    label.meta {
      display: inline-flex;
      align-items: center;
      gap: 8px;
      min-height: 48px;
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 0 10px;
      white-space: normal;
      background: var(--surface-soft);
    }

    input[type="checkbox"] {
      flex: 0 0 auto;
      width: 18px;
      min-height: 18px;
      accent-color: var(--accent);
      padding: 0;
      border-radius: 4px;
    }

    .agent-log {
      display: grid;
      gap: 8px;
      max-height: 240px;
      overflow: auto;
      border-top: 1px solid var(--border);
      padding-top: 12px;
    }

    .log-entry {
      display: grid;
      gap: 4px;
      padding: 14px;
      border: 1px solid var(--border);
      border-radius: 14px;
      background: var(--surface-soft);
    }

    .log-entry pre {
      margin: 0;
      color: var(--text-secondary);
      white-space: pre-wrap;
      overflow-wrap: anywhere;
      font: 13px/1.4 "Nunito Sans", sans-serif;
      font-variant-numeric: tabular-nums;
    }

    .quick-actions {
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin-top: 6px;
    }

    .quick-actions button {
      min-height: 36px;
      border-radius: 10px;
      padding: 0 12px;
      font-size: 12px;
    }

    @media (max-width: 420px) {
      .agent-controls {
        grid-template-columns: 1fr;
      }
    }

    @media (max-width: 759px) {
      header {
        gap: 6px;
      }

      .mobile-remote {
        display: block;
      }

      body:not(.mobile-advanced-visible) main {
        display: none;
      }

      body.mobile-advanced-visible main {
        display: flex;
      }

      body.mobile-advanced-visible .mobile-remote-shell {
        min-height: auto;
      }
    }

    @media (min-width: 760px) {
      body {
        font-size: 14px;
      }

      header {
        align-items: center;
        flex-direction: row;
        gap: 24px;
        padding: 18px 24px;
      }

      h1 {
        font-size: 36px;
      }

      .brand-logo {
        width: 44px;
        height: 44px;
      }

      main {
        display: grid;
        grid-template-columns: minmax(220px, 300px) minmax(0, 1fr);
        min-height: calc(100vh - 69px);
      }

      aside {
        order: 0;
        border-top: 0;
        border-right: 1px solid var(--border);
      }

      section {
        order: 0;
        overflow: auto;
      }

      .detail {
        padding: 24px;
      }

      .detail-head,
      .agent-head {
        display: flex;
        align-items: center;
        justify-content: space-between;
      }

      .agent-controls {
        display: flex;
        align-items: center;
        justify-content: flex-end;
        flex-wrap: wrap;
      }

      .agent-controls label,
      .agent-controls button {
        width: auto;
      }

      .agent-form {
        grid-template-columns: minmax(0, 1fr) auto;
      }

      input {
        min-height: 44px;
        font-size: 15px;
      }

      label.meta {
        min-height: 44px;
        border: 0;
        border-radius: 0;
        padding: 0;
        white-space: nowrap;
      }

      .window-actions {
        justify-content: flex-end;
      }
    }
  </style>
</head>
<body>
  <header>
    <div class="brand">
      <img class="brand-logo" src="/assets/aspi_logo.png" alt="" width="44" height="44">
      <h1>Aspi</h1>
    </div>
    <div id="status" class="status">Starting...</div>
  </header>
  <section class="mobile-remote" aria-labelledby="mobile-remote-title">
    <div class="mobile-remote-shell">
      <div class="mobile-remote-card">
        <div class="mobile-remote-brand">
          <img class="mobile-remote-logo" src="/assets/aspi_logo.png" alt="" width="48" height="48">
          <div>
            <div class="mobile-eyebrow">Aspi Remote</div>
            <h2 id="mobile-remote-title" class="mobile-remote-title">Control your Mac</h2>
          </div>
        </div>
        <form id="mobile-remote-form" class="mobile-remote-form">
          <div class="mobile-command-row">
            <input id="mobile-prompt" autocomplete="off" autocapitalize="sentences" enterkeyhint="send" placeholder="Tell Aspi what to do">
            <button id="mobile-run" class="mobile-send-button primary" type="submit">Send</button>
          </div>
          <button id="mobile-dictate" class="mobile-dictate-button" type="button">
            <span class="mobile-mic-icon" aria-hidden="true">
              <svg viewBox="0 0 24 24" fill="none" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round">
                <path d="M12 14a3 3 0 0 0 3-3V6a3 3 0 0 0-6 0v5a3 3 0 0 0 3 3Z"></path>
                <path d="M19 10v1a7 7 0 0 1-14 0v-1"></path>
                <path d="M12 18v3"></path>
                <path d="M8 21h8"></path>
              </svg>
            </span>
            <span class="mobile-dictate-copy">
              <span id="mobile-dictate-title" class="mobile-dictate-title">Dictate</span>
              <span class="mobile-dictate-meta">Voice command</span>
            </span>
          </button>
        </form>
        <div id="mobile-remote-status" class="mobile-remote-status">Checking your Mac...</div>
      </div>
      <button id="mobile-advanced-toggle" class="mobile-advanced-toggle" type="button" aria-expanded="false">Advanced controls</button>
    </div>
  </section>
  <main>
    <aside>
      <div class="toolbar">
        <button id="refresh" class="primary" type="button">Refresh</button>
      </div>
      <div id="apps" class="app-list"></div>
    </aside>
    <section>
      <div class="detail">
        <div class="agent">
          <div class="agent-head">
            <div class="agent-title">
              <div class="title">Desktop Agent</div>
              <div id="agent-availability" class="meta">Hi, what should I do?</div>
            </div>
            <div class="agent-controls">
              <span class="meta">Local Gemma</span>
              <button id="agent-local-install" type="button">Set Up Local Model</button>
              <button id="agent-local-start" type="button">Start</button>
              <button id="agent-local-stop" type="button">Stop</button>
              <button id="agent-refresh" type="button">Check</button>
            </div>
          </div>
          <form id="agent-form" class="agent-form">
            <input id="agent-prompt" autocomplete="off" placeholder="Ask the agent to do something on your desktop">
            <button id="agent-run" class="primary" type="submit">Run</button>
          </form>
          <div id="agent-log" class="agent-log">
            <div class="meta">Agent runs will appear here.</div>
          </div>
        </div>
        <div class="detail-head">
          <div>
            <div id="selected-app" class="title">Select an app</div>
            <div id="selected-meta" class="meta"></div>
          </div>
        </div>
        <div id="windows" class="window-list">
          <div class="empty">No app selected</div>
        </div>
      </div>
    </section>
  </main>
  <script>
    const state = {
      apps: [],
      windows: [],
      selectedBundleID: null,
      selectedWindowID: null,
      agentAvailable: false,
      agentRunning: false,
      activeAgentRuns: 0,
      nextAgentCursorSerial: 1,
      localModelEnabled: true,
      permissionsReady: false,
      permissionsMessage: "",
      mobileAdvancedVisible: false,
      recognition: null,
      dictating: false,
      cursor: { id: "aspi", name: "Aspi", color: "#FF6A00" }
    };

    const statusEl = document.querySelector("#status");
    const appsEl = document.querySelector("#apps");
    const windowsEl = document.querySelector("#windows");
    const selectedAppEl = document.querySelector("#selected-app");
    const selectedMetaEl = document.querySelector("#selected-meta");
    const refreshButton = document.querySelector("#refresh");
    const agentAvailabilityEl = document.querySelector("#agent-availability");
    const agentLocalInstallButton = document.querySelector("#agent-local-install");
    const agentLocalStartButton = document.querySelector("#agent-local-start");
    const agentLocalStopButton = document.querySelector("#agent-local-stop");
    const agentRefreshButton = document.querySelector("#agent-refresh");
    const agentForm = document.querySelector("#agent-form");
    const agentPromptEl = document.querySelector("#agent-prompt");
    const agentRunButton = document.querySelector("#agent-run");
    const agentLogEl = document.querySelector("#agent-log");
    const mobileRemoteForm = document.querySelector("#mobile-remote-form");
    const mobilePromptEl = document.querySelector("#mobile-prompt");
    const mobileRunButton = document.querySelector("#mobile-run");
    const mobileDictateButton = document.querySelector("#mobile-dictate");
    const mobileDictateTitleEl = document.querySelector("#mobile-dictate-title");
    const mobileRemoteStatusEl = document.querySelector("#mobile-remote-status");
    const mobileAdvancedToggle = document.querySelector("#mobile-advanced-toggle");

    function setStatus(message, kind = "") {
      statusEl.textContent = message;
      statusEl.className = `status ${kind}`;
    }

    function setMobileRemoteStatus(message, kind = "") {
      mobileRemoteStatusEl.textContent = message;
      mobileRemoteStatusEl.className = `mobile-remote-status ${kind}`;
    }

    function syncRunControls() {
      const disabled = !state.agentAvailable;
      agentRunButton.disabled = disabled;
      mobileRunButton.disabled = disabled;
      mobilePromptEl.disabled = false;
      mobileDictateButton.disabled = false;
    }

    function makeAgentCursor() {
      const serial = state.nextAgentCursorSerial++;
      const colors = ["#FF6A00", "#00BFA6", "#248BFF", "#E34B9A", "#FFC400", "#20C46B"];
      return {
        id: `aspi-agent-${serial}-${Date.now().toString(36)}`,
        name: "Aspi",
        color: colors[(Math.max(1, serial) - 1) % colors.length]
      };
    }

    function finishAgentRun() {
      state.activeAgentRuns = Math.max(0, state.activeAgentRuns - 1);
      state.agentRunning = state.activeAgentRuns > 0;
      if (!state.agentRunning) {
        state.nextAgentCursorSerial = 1;
      }
    }

    function makeRunID() {
      return `agent-run-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
    }

    function agentLogContainer(runID) {
      if (!runID) {
        agentLogEl.textContent = "";
        return agentLogEl;
      }
      let container = document.querySelector(`[data-agent-run-id="${runID}"]`);
      if (!container) {
        container = document.createElement("div");
        container.className = "log-entry";
        container.dataset.agentRunId = runID;
        agentLogEl.prepend(container);
      }
      container.textContent = "";
      return container;
    }

    function setMobileAdvancedVisible(visible) {
      state.mobileAdvancedVisible = visible;
      document.body.classList.toggle("mobile-advanced-visible", visible);
      mobileAdvancedToggle.setAttribute("aria-expanded", String(visible));
      mobileAdvancedToggle.textContent = visible ? "Hide advanced controls" : "Advanced controls";
    }

    async function api(path, body) {
      const payload = await requestJSON(path, body);
      if (payload.httpError || payload.ok === false) {
        throw new Error(payload.message || payload.summary || payload.error || `Request failed: ${path}`);
      }
      return payload;
    }

    async function requestJSON(path, body) {
      const response = await fetch(path, {
        method: body === undefined ? "GET" : "POST",
        headers: body === undefined ? {} : { "content-type": "application/json" },
        body: body === undefined ? undefined : JSON.stringify(body)
      });
      const payload = await response.json();
      payload.httpError = !response.ok;
      return payload;
    }

    function appLabel(app) {
      return app.name || app.bundleID || "Unknown app";
    }

    function renderApps() {
      appsEl.textContent = "";
      const visibleApps = state.apps.filter(app => app.onscreenWindowCount > 0);
      if (visibleApps.length === 0) {
        const empty = document.createElement("div");
        empty.className = "empty";
        empty.textContent = "No visible windows";
        appsEl.append(empty);
        return;
      }

      for (const app of visibleApps) {
        const row = document.createElement("button");
        row.type = "button";
        row.className = "app-row";
        row.setAttribute("aria-selected", String(app.bundleID === state.selectedBundleID));
        row.innerHTML = `
          <span class="title"></span>
          <span class="meta"></span>
        `;
        row.querySelector(".title").textContent = appLabel(app);
        row.querySelector(".meta").textContent = `${app.onscreenWindowCount} window${app.onscreenWindowCount === 1 ? "" : "s"} - ${app.bundleID}`;
        row.addEventListener("click", () => selectApp(app));
        appsEl.append(row);
      }
    }

    function renderWindows() {
      windowsEl.textContent = "";
      if (!state.selectedBundleID) {
        const empty = document.createElement("div");
        empty.className = "empty";
        empty.textContent = "No app selected";
        windowsEl.append(empty);
        return;
      }
      if (state.windows.length === 0) {
        const empty = document.createElement("div");
        empty.className = "empty";
        empty.textContent = "No windows found";
        windowsEl.append(empty);
        return;
      }

      for (const win of state.windows) {
        const row = document.createElement("div");
        row.className = "window-row";
        row.setAttribute("aria-selected", String(win.windowID === state.selectedWindowID));
        const title = document.createElement("div");
        title.className = "title";
        title.textContent = win.title || "(Untitled window)";

        const meta = document.createElement("div");
        meta.className = "meta";
        const frame = win.frameAppKit;
        meta.textContent = `${win.windowID} - ${Math.round(frame.width)}x${Math.round(frame.height)} at ${Math.round(frame.x)}, ${Math.round(frame.y)}`;

        const actions = document.createElement("div");
        actions.className = "window-actions";
        const highlight = document.createElement("button");
        highlight.type = "button";
        highlight.className = "primary";
        highlight.textContent = "Highlight";
        highlight.addEventListener("click", () => highlightWindow(win));
        actions.append(highlight);

        row.append(title, meta, actions);
        row.addEventListener("click", event => {
          if (event.target !== highlight) {
            highlightWindow(win);
          }
        });
        windowsEl.append(row);
      }
    }

    async function refresh() {
      refreshButton.disabled = true;
      setStatus("Loading windows...");
      try {
        const bootstrap = await api("/v1/bootstrap");
        state.permissionsReady = bootstrap.instructions.ready === true;
        state.permissionsMessage = bootstrap.instructions.summary || "macOS permissions are required.";
        if (!bootstrap.instructions.ready) {
          setStatus("Permissions needed", "warn");
        }
        await refreshAgentAvailability();
        if (!state.permissionsReady) {
          state.apps = [];
          state.windows = [];
          renderApps();
          renderWindows();
          return;
        }
        const apps = await api("/v1/list_apps", {});
        state.apps = apps.runningApps || [];
        if (!state.selectedBundleID || !state.apps.some(app => app.bundleID === state.selectedBundleID)) {
          const first = state.apps.find(app => app.onscreenWindowCount > 0);
          state.selectedBundleID = first ? first.bundleID : null;
        }
        renderApps();
        if (state.selectedBundleID) {
          const app = state.apps.find(item => item.bundleID === state.selectedBundleID);
          await loadWindows(app);
        } else {
          state.windows = [];
          renderWindows();
        }
        setStatus("Ready", "ok");
      } catch (error) {
        setStatus(error.message, "error");
      } finally {
        refreshButton.disabled = false;
      }
    }

    async function selectApp(app) {
      state.selectedBundleID = app.bundleID;
      state.selectedWindowID = null;
      renderApps();
      await loadWindows(app);
    }

    async function loadWindows(app) {
      selectedAppEl.textContent = app ? appLabel(app) : "Select an app";
      selectedMetaEl.textContent = app ? app.bundleID : "";
      windowsEl.innerHTML = `<div class="empty">Loading...</div>`;
      try {
        const payload = await api("/v1/list_windows", { app: app.bundleID });
        state.windows = payload.windows || [];
        renderWindows();
      } catch (error) {
        state.windows = [];
        windowsEl.innerHTML = `<div class="empty"></div>`;
        windowsEl.querySelector(".empty").textContent = error.message;
        setStatus(error.message, "error");
      }
    }

    async function highlightWindow(win) {
      state.selectedWindowID = win.windowID;
      renderWindows();
      setStatus(`Highlighting ${win.title || win.windowID}...`);
      try {
        await api("/v1/highlight_window", {
          window: win.windowID,
          cursor: state.cursor,
          holdSeconds: 1.6
        });
        setStatus("Highlighted", "ok");
      } catch (error) {
        setStatus(error.message, "error");
      }
    }

    function selectedWindowHint() {
      return state.selectedWindowID || null;
    }

    async function refreshAgentAvailability() {
      if (!state.permissionsReady) {
        state.agentAvailable = false;
        agentAvailabilityEl.textContent = "Permissions needed";
        syncRunControls();
        setMobileRemoteStatus(state.permissionsMessage || "Grant macOS permissions on your Mac first.", "warn");
        renderAgentMessage("Permissions", state.permissionsMessage || "Grant Accessibility and Screen Recording, then relaunch.");
        return;
      }
      try {
        const availability = await requestJSON("/v1/agent/availability");
        const defaultMode = availability.defaultMode || "localMLX";
        const defaultReady = defaultMode === "localMLX"
          ? availability.localModelAvailable === true
          : availability.available === true;
        state.agentAvailable = availability.available === true && defaultReady;
        state.localModelEnabled = availability.localModelEnabled === true;
        if (state.agentAvailable) {
          agentAvailabilityEl.textContent = "Ready for desktop control";
          agentAvailabilityEl.className = "meta";
          syncRunControls();
          setMobileRemoteStatus("Ready. Send a command to your Mac.", "ok");
        } else {
          const reason = defaultMode === "localMLX"
            ? availability.localModelUnavailableReason
            : availability.unavailableReason;
          const recovery = defaultMode === "localMLX"
            ? availability.localModelRecovery
            : availability.recovery;
          agentAvailabilityEl.textContent = reason ? `Unavailable: ${reason}` : "Agent unavailable";
          agentAvailabilityEl.className = "meta";
          syncRunControls();
          setMobileRemoteStatus(reason ? `Not ready: ${reason}` : "Aspi is not ready yet.", "warn");
          renderAgentMessage("Availability", (recovery || []).join("\\n") || "Selected agent mode is unavailable.");
        }
      } catch (error) {
        state.agentAvailable = false;
        agentAvailabilityEl.textContent = error.message;
        syncRunControls();
        setMobileRemoteStatus(error.message, "error");
      }
    }

    function renderAgentMessage(title, body, runID = null) {
      const container = agentLogContainer(runID);
      const entry = document.createElement("div");
      entry.className = runID ? "" : "log-entry";
      const heading = document.createElement("div");
      heading.className = "title";
      heading.textContent = title;
      const pre = document.createElement("pre");
      pre.textContent = body;
      entry.append(heading, pre);
      container.append(entry);
    }

    function shortPreview(text, limit = 700) {
      if (!text) {
        return "";
      }
      return text.length > limit ? `${text.slice(0, limit)}\\n[truncated]` : text;
    }

    function renderAgentRun(result, runID = null) {
      const container = agentLogContainer(runID);
      const summary = document.createElement("div");
      summary.className = runID ? "" : "log-entry";
      const title = document.createElement("div");
      title.className = "title";
      title.textContent = result.ok ? "Completed" : result.status || "Agent response";
      const pre = document.createElement("pre");
      pre.textContent = [result.summary, ...(result.warnings || [])].filter(Boolean).join("\\n");
      summary.append(title, pre);
      container.append(summary);

      for (const step of result.steps || []) {
        const entry = document.createElement("div");
        entry.className = runID ? "" : "log-entry";
        const heading = document.createElement("div");
        heading.className = "title";
        heading.textContent = `${step.index}. ${step.tool} - ${step.ok ? "ok" : "failed"}`;
        const body = document.createElement("pre");
        body.textContent = [
          step.request,
          step.targetWindow ? `window: ${step.targetWindow}` : "",
          step.summary,
          step.responsePreview ? `result: ${shortPreview(step.responsePreview)}` : ""
        ].filter(Boolean).join("\\n");
        entry.append(heading, body);
        container.append(entry);
      }

      if ((result.suggestedActions || []).length) {
        const entry = document.createElement("div");
        entry.className = runID ? "" : "log-entry";
        const heading = document.createElement("div");
        heading.className = "title";
        heading.textContent = "Want a next move?";
        const body = document.createElement("pre");
        body.textContent = "Based on the completed steps and current screen, Aspi can continue with:";
        const actions = document.createElement("div");
        actions.className = "quick-actions";
        for (const action of result.suggestedActions || []) {
          const button = document.createElement("button");
          button.type = "button";
          button.textContent = action.title || "Run";
          button.title = action.prompt || "";
          button.addEventListener("click", () => {
            if (action.prompt) {
              runAgent(action.prompt);
            }
          });
          actions.append(button);
        }
        entry.append(heading, body, actions);
        container.append(entry);
      }
    }

    async function runAgent(prompt) {
      const runID = makeRunID();
      state.activeAgentRuns += 1;
      state.agentRunning = true;
      const cursor = makeAgentCursor();
      syncRunControls();
      agentPromptEl.value = "";
      mobilePromptEl.value = "";
      setStatus("Agent running...");
      setMobileRemoteStatus("Running your command...");
      renderAgentMessage("Running", prompt, runID);
      try {
        const result = await requestJSON("/v1/agent/run", {
          prompt,
          selectedWindow: selectedWindowHint(),
          mode: null,
          cursor,
          maxSteps: null
        });
        renderAgentRun(result, runID);
        const mobileSummary = [result.summary, ...(result.warnings || [])].filter(Boolean).join(" ") || (result.ok ? "Done." : "Aspi finished with a warning.");
        setStatus(result.ok ? "Agent completed" : result.summary, result.ok ? "ok" : "warn");
        setMobileRemoteStatus(mobileSummary, result.ok ? "ok" : "warn");
        await refresh();
        setMobileRemoteStatus(mobileSummary, result.ok ? "ok" : "warn");
      } catch (error) {
        renderAgentMessage("Agent failed", error.message, runID);
        setStatus(error.message, "error");
        setMobileRemoteStatus(error.message, "error");
      } finally {
        finishAgentRun();
        syncRunControls();
      }
    }

    function speechRecognitionClass() {
      return window.SpeechRecognition || window.webkitSpeechRecognition || null;
    }

    function stopDictation() {
      if (state.recognition) {
        state.recognition.stop();
      }
    }

    function startDictation() {
      const Recognition = speechRecognitionClass();
      if (!Recognition) {
        mobilePromptEl.focus();
        setMobileRemoteStatus("Dictation is not available here. Use your keyboard microphone, then tap Send.", "warn");
        return;
      }
      if (state.dictating) {
        stopDictation();
        return;
      }

      const recognition = new Recognition();
      state.recognition = recognition;
      recognition.lang = navigator.language || "en-US";
      recognition.interimResults = true;
      recognition.continuous = false;
      state.dictating = true;
      mobileDictateButton.classList.add("is-listening");
      mobileDictateTitleEl.textContent = "Listening";
      setMobileRemoteStatus("Listening...");

      recognition.onresult = event => {
        let transcript = "";
        for (const result of event.results) {
          transcript += result[0].transcript;
        }
        mobilePromptEl.value = transcript.trim();
        agentPromptEl.value = mobilePromptEl.value;
      };
      recognition.onerror = event => {
        const message = event.error ? `Dictation stopped: ${event.error}` : "Dictation stopped.";
        setMobileRemoteStatus(message, "warn");
      };
      recognition.onend = () => {
        state.dictating = false;
        state.recognition = null;
        mobileDictateButton.classList.remove("is-listening");
        mobileDictateTitleEl.textContent = "Dictate";
        if (mobilePromptEl.value.trim()) {
          setMobileRemoteStatus("Command captured. Tap Send when ready.", "ok");
        } else {
          setMobileRemoteStatus("No speech captured. Try again or type the command.", "warn");
        }
      };
      recognition.start();
    }

    refreshButton.addEventListener("click", refresh);
    agentRefreshButton.addEventListener("click", refreshAgentAvailability);
    agentLocalInstallButton.addEventListener("click", async () => {
      agentLocalInstallButton.disabled = true;
      renderAgentMessage("Local Gemma", "Setting up the local model runtime. Aspi may download private Python and MLX packages...");
      try {
        const status = await requestJSON("/v1/agent/local_model/install", {});
        renderAgentMessage("Local Gemma", [`Runner: ${status.runner || "mlxVLM"}`, status.summary, ...(status.recovery || []), ...(status.notes || [])].join("\\n"));
        await refreshAgentAvailability();
      } catch (error) {
        renderAgentMessage("Local Gemma failed", error.message);
      } finally {
        agentLocalInstallButton.disabled = false;
      }
    });
    agentLocalStartButton.addEventListener("click", async () => {
      agentLocalStartButton.disabled = true;
      renderAgentMessage("Local Gemma", "Starting the configured MLX runner. The first run may download the model.");
      try {
        const status = await requestJSON("/v1/agent/local_model/start", {});
        renderAgentMessage("Local Gemma", [`Runner: ${status.runner || "mlxVLM"}`, status.summary, ...(status.recovery || []), ...(status.notes || [])].join("\\n"));
        await refreshAgentAvailability();
      } catch (error) {
        renderAgentMessage("Local Gemma failed", error.message);
      } finally {
        agentLocalStartButton.disabled = false;
      }
    });
    agentLocalStopButton.addEventListener("click", async () => {
      agentLocalStopButton.disabled = true;
      try {
        const status = await requestJSON("/v1/agent/local_model/stop", {});
        renderAgentMessage("Local Gemma", status.summary);
        await refreshAgentAvailability();
      } catch (error) {
        renderAgentMessage("Local Gemma failed", error.message);
      } finally {
        agentLocalStopButton.disabled = false;
      }
    });
    agentForm.addEventListener("submit", event => {
      event.preventDefault();
      const prompt = agentPromptEl.value.trim();
      if (prompt) {
        mobilePromptEl.value = prompt;
        runAgent(prompt);
      }
    });
    mobileRemoteForm.addEventListener("submit", event => {
      event.preventDefault();
      const prompt = mobilePromptEl.value.trim();
      if (!prompt) {
        mobilePromptEl.focus();
        setMobileRemoteStatus("Type or dictate a command first.", "warn");
        return;
      }
      agentPromptEl.value = prompt;
      runAgent(prompt);
    });
    mobilePromptEl.addEventListener("input", () => {
      agentPromptEl.value = mobilePromptEl.value;
    });
    mobileDictateButton.addEventListener("click", startDictation);
    mobileAdvancedToggle.addEventListener("click", () => setMobileAdvancedVisible(!state.mobileAdvancedVisible));
    setMobileAdvancedVisible(false);
    refresh();
  </script>
</body>
</html>
"""#
    }
}
