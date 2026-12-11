"""Web control fallback UI served at GET / and GET /control, faithful to Aspi's warm orange design."""

from __future__ import annotations


def render_control_panel_html() -> str:
    return """<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Aspi Control — Arch Linux / Omarchy</title>
  <style>
    :root {
      color-scheme: light;
      --bg: #f7f4ef;
      --surface: #ffffff;
      --surface-soft: #fbfaf8;
      --surface-raised: #fff7f0;
      --border: #eadfd4;
      --border-strong: #d8cabe;
      --text: #1d1b1a;
      --text-dim: #746a61;
      --accent: #ff6a00;
      --accent-strong: #e95f00;
      --accent-soft: rgba(255, 106, 0, 0.12);
      --ok: #2f8f55;
      --warn: #a36a14;
      --err: #c84f00;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: var(--bg);
      color: var(--text);
      font: 15px/1.5 ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif;
    }
    header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 14px 20px;
      background: rgba(247, 244, 239, 0.94);
      border-bottom: 1px solid var(--border);
      position: sticky;
      top: 0;
      z-index: 10;
      backdrop-filter: blur(12px);
    }
    .brand { display: flex; align-items: center; gap: 12px; }
    .brand img { width: 38px; height: 38px; border-radius: 10px; box-shadow: 0 6px 16px rgba(255,106,0,.18); }
    .brand h1 { margin: 0; font-size: 24px; font-weight: 800; letter-spacing: -0.02em; }
    .brand small { display: block; color: var(--text-dim); font-size: 12px; }
    .layout { display: grid; grid-template-columns: 220px 1fr; min-height: calc(100vh - 68px); }
    nav {
      border-right: 1px solid var(--border);
      background: var(--surface-soft);
      padding: 14px 10px;
      display: flex;
      flex-direction: column;
      gap: 4px;
    }
    nav button {
      text-align: left;
      border: 0;
      background: transparent;
      padding: 10px 12px;
      border-radius: 10px;
      font: inherit;
      font-weight: 600;
      color: var(--text-dim);
      cursor: pointer;
    }
    nav button.active { background: var(--accent-soft); color: var(--accent-strong); }
    main { padding: 20px 24px; max-width: 980px; }
    .panel { display: none; }
    .panel.active { display: block; }
    .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 16px 18px;
      margin-bottom: 16px;
      box-shadow: 0 8px 24px rgba(62, 45, 31, 0.05);
    }
    .row { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; }
    textarea, input, select {
      width: 100%;
      padding: 10px 12px;
      border: 1px solid var(--border-strong);
      border-radius: 10px;
      background: var(--surface);
      color: var(--text);
      font: inherit;
    }
    textarea { min-height: 82px; resize: vertical; font-size: 16px; }
    .btn {
      border: 1px solid var(--border-strong);
      background: var(--surface);
      color: var(--text);
      padding: 8px 14px;
      border-radius: 10px;
      font: inherit;
      font-weight: 600;
      cursor: pointer;
    }
    .btn.primary { background: var(--accent); border-color: var(--accent); color: #fff; }
    .btn.primary:hover { background: var(--accent-strong); }
    .btn.danger { background: #fff0e6; border-color: #f0b08a; color: var(--err); }
    .pill {
      display: inline-block;
      padding: 3px 9px;
      border-radius: 999px;
      font-size: 12px;
      font-weight: 700;
      background: var(--accent-soft);
      color: var(--accent-strong);
    }
    .pill.ok { background: rgba(47,143,85,.13); color: var(--ok); }
    .pill.warn { background: rgba(163,106,20,.14); color: var(--warn); }
    pre {
      background: #1b1918;
      color: #f6f2ed;
      padding: 12px 14px;
      border-radius: 10px;
      overflow-x: auto;
      font-size: 12.5px;
      white-space: pre-wrap;
    }
    .win-item {
      display: flex;
      justify-content: space-between;
      align-items: center;
      padding: 8px 10px;
      border-bottom: 1px solid var(--border);
      gap: 10px;
    }
    .win-item:last-child { border-bottom: 0; }
    .muted { color: var(--text-dim); font-size: 13px; }
    label { display: block; font-weight: 600; margin: 10px 0 4px; font-size: 13px; }
    @media (max-width: 760px) {
      .layout { grid-template-columns: 1fr; }
      nav { flex-direction: row; overflow-x: auto; border-right: 0; border-bottom: 1px solid var(--border); }
    }
  </style>
</head>
<body>
  <header>
    <div class="brand">
      <img src="/assets/aspi_logo.png" alt="Aspi">
      <div>
        <h1>Aspi</h1>
        <small>Arch Linux / Omarchy Desktop &amp; Coding-Agent Cowork Bridge</small>
      </div>
    </div>
    <div class="row">
      <span id="statusBadge" class="pill">Connecting...</span>
      <button class="btn" onclick="refreshAll()">Refresh</button>
    </div>
  </header>

  <div class="layout">
    <nav>
      <button class="active" onclick="showTab('agent', this)">Agent</button>
      <button onclick="showTab('api', this)">Local API</button>
      <button onclick="showTab('perms', this)">Permissions</button>
      <button onclick="showTab('modes', this)">Agent Modes</button>
      <button onclick="showTab('voice', this)">Voice Output</button>
    </nav>

    <main>
      <section id="tab-agent" class="panel active">
        <div class="card">
          <div class="row" style="justify-content:space-between;margin-bottom:8px;">
            <strong>Ask Aspi (Cowork + Desktop)</strong>
            <span id="activeAgentPill" class="pill">Coding Agent</span>
          </div>
          <textarea id="promptInput" placeholder="e.g. 'open YouTube', 'highlight Foot', 'look at my screen and summarize it', or 'organize files in ~/Downloads'"></textarea>
          <div class="row" style="margin-top:10px;justify-content:space-between;">
            <div class="row">
              <button id="runBtn" class="btn primary" onclick="runPrompt()">Run</button>
              <button id="stopBtn" class="btn danger" onclick="cancelRun()">Stop / Cancel</button>
              <button class="btn" onclick="resetSession()">New Session</button>
            </div>
            <span id="selectedWindowLabel" class="muted">Target: active window</span>
          </div>
        </div>

        <div class="card">
          <strong>Result &amp; Steps</strong>
          <div id="followUps" class="row" style="margin:8px 0;"></div>
          <pre id="agentOutput">Ready. Press Super+Shift+A anywhere or enter a task above.</pre>
        </div>

        <div class="card">
          <div class="row" style="justify-content:space-between;margin-bottom:8px;">
            <strong>Learned Skills &amp; Shortcuts (Auto-Learned)</strong>
            <div class="row">
              <button class="btn" onclick="loadSkills()">Refresh</button>
              <button class="btn danger" onclick="clearSkills()">Clear All</button>
            </div>
          </div>
          <div id="skillsList" class="muted">Loading...</div>
        </div>

        <div class="card">
          <div class="row" style="justify-content:space-between;margin-bottom:8px;">
            <strong>Visible Hyprland Windows</strong>
            <button class="btn" onclick="loadWindows()">Reload Windows</button>
          </div>
          <div id="windowList" class="muted">Loading...</div>
        </div>
      </section>

      <section id="tab-api" class="panel">
        <div class="card">
          <strong>Local Loopback API</strong>
          <p class="muted">Clients read <code>${TMPDIR:-/tmp}/aspi/runtime-manifest.json</code> for the active URL.</p>
          <pre id="apiInfo">Loading...</pre>
        </div>
      </section>

      <section id="tab-perms" class="panel">
        <div class="card">
          <strong>Linux / Hyprland System Checks</strong>
          <div id="permsList">Loading...</div>
        </div>
      </section>

      <section id="tab-modes" class="panel">
        <div class="card">
          <strong>Coding Agent (Default — No API Key Required)</strong>
          <label for="backendSelect">Primary Execution Mode</label>
          <select id="backendSelect">
            <option value="coding_agent">Coding Agent CLI (Recommended)</option>
            <option value="api">Optional OpenAI-Compatible / Ollama API</option>
            <option value="instant">Instant Fast-Path Only</option>
          </select>

          <label for="codingAgentSelect">Coding Agent CLI</label>
          <select id="codingAgentSelect"></select>

          <label for="codingAgentModel">Optional Model Override (leave blank for CLI default)</label>
          <input id="codingAgentModel" placeholder="e.g. sonnet, opus, o3, or leave blank">

          <label for="quickModel">Fast Tier Model for Quick Tasks / Q&amp;A (leave blank to use main model)</label>
          <input id="quickModel" placeholder="e.g. flash, haiku, or leave blank">

          <label for="workspaceDir">Cowork Workspace Directory</label>
          <input id="workspaceDir" placeholder="/home/user">

          <label for="interactionMode">Interaction Style</label>
          <select id="interactionMode">
            <option value="end_user">End-User Mode — Real mouse glides, clicks, drags &amp; visible typing (Recommended)</option>
            <option value="fast">Fast Mode — Instant shortcuts, AT-SPI &amp; background shell</option>
          </select>

          <label for="safetyMode">Safety &amp; Guardrails</label>
          <select id="safetyMode">
            <option value="auto_with_guardrails">Auto-run with Destructive-Shell Guardrails (Recommended)</option>
            <option value="confirm_destructive">Ask before Destructive Commands</option>
            <option value="unrestricted">Unrestricted</option>
          </select>

          <label for="timeoutSeconds">Task Timeout (Long-Running Jobs)</label>
          <select id="timeoutSeconds">
            <option value="0">Unlimited — run until done (Recommended)</option>
            <option value="1800">30 minutes</option>
            <option value="3600">1 hour</option>
            <option value="7200">2 hours</option>
            <option value="14400">4 hours</option>
          </select>

          <label for="inactivityTimeoutSeconds">Inactivity Safeguard (stop only if completely silent)</label>
          <select id="inactivityTimeoutSeconds">
            <option value="0">Off (never kill silent scripts)</option>
            <option value="600">10 minutes of silence</option>
            <option value="1800">30 minutes of silence</option>
            <option value="3600">1 hour of silence</option>
          </select>

          <hr style="border:0;border-top:1px solid var(--border);margin:18px 0;">
          <strong>Optional API / Local Ollama Fallback</strong>
          <label for="apiBaseURL">API Base URL</label>
          <input id="apiBaseURL" placeholder="http://127.0.0.1:11434/v1">
          <label for="apiModel">API Model ID</label>
          <input id="apiModel" placeholder="e.g. llama3.2, qwen2.5, gpt-4.1">
          <label for="apiKeyEnvVar">API Key Environment Variable Name</label>
          <input id="apiKeyEnvVar" placeholder="OPENAI_API_KEY">

          <div class="row" style="margin-top:14px;">
            <button class="btn primary" onclick="saveSettings()">Save Settings</button>
            <span id="saveMsg" class="muted"></span>
          </div>
        </div>
      </section>

      <section id="tab-voice" class="panel">
        <div class="card">
          <strong>Sound Effects &amp; Live Voice Dictation</strong>
          <label><input type="checkbox" id="sfxToggle" style="width:auto;margin-right:8px;">Play Aspi cursor &amp; completion sound effects</label>

          <label for="voiceModeSelect">Voice Dictation Mode</label>
          <select id="voiceModeSelect">
            <option value="off">Off</option>
            <option value="summaries">Summaries Only</option>
            <option value="actions">Every Action + Summaries (Recommended)</option>
          </select>

          <label for="ttsEngineSelect">TTS Engine</label>
          <select id="ttsEngineSelect">
            <option value="auto">Auto (Piper &rarr; Kokoro &rarr; espeak-ng)</option>
            <option value="piper">Piper (Local Neural)</option>
            <option value="kokoro">Kokoro (Local Neural)</option>
            <option value="espeak-ng">espeak-ng (Lightweight Offline)</option>
          </select>

          <label for="ttsVoiceInput">Voice Name (leave as <code>auto</code> for engine default)</label>
          <input id="ttsVoiceInput" placeholder="auto, en_US-lessac-medium, am_michael, en-us">

          <label for="ttsSpeedSelect">Speech Speed</label>
          <select id="ttsSpeedSelect">
            <option value="0.85">0.85x (Slower)</option>
            <option value="1">1.0x (Normal)</option>
            <option value="1.15">1.15x (Brisk)</option>
            <option value="1.3">1.3x (Fast)</option>
            <option value="1.5">1.5x (Very Fast)</option>
          </select>

          <div id="voiceStatusBox" class="muted" style="margin-top:12px;">Checking TTS engines...</div>

          <div class="row" style="margin-top:14px;">
            <button class="btn primary" onclick="saveSettings()">Save Voice Settings</button>
            <button class="btn" onclick="testVoice()">Test Voice</button>
            <button class="btn" onclick="stopVoice()">Stop Speaking</button>
            <span id="voiceMsg" class="muted"></span>
          </div>
        </div>
      </section>
    </main>
  </div>

  <script>
    let selectedWindowId = null;

    function showTab(name, btn) {
      document.querySelectorAll('.panel').forEach(p => p.classList.remove('active'));
      document.querySelectorAll('nav button').forEach(b => b.classList.remove('active'));
      document.getElementById('tab-' + name).classList.add('active');
      if (btn) btn.classList.add('active');
    }

    async function api(path, body) {
      const opts = body === undefined
        ? { method: 'GET' }
        : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) };
      const res = await fetch(path, opts);
      return await res.json();
    }

    async function loadBootstrap() {
      const boot = await api('/v1/bootstrap');
      const badge = document.getElementById('statusBadge');
      badge.textContent = boot.instructions.ready ? 'Ready' : 'Needs Setup';
      badge.className = 'pill ' + (boot.instructions.ready ? 'ok' : 'warn');
      document.getElementById('apiInfo').textContent = JSON.stringify({
        baseURL: boot.baseURL,
        contractVersion: boot.contractVersion,
        routes: boot.routes.map(r => r.method + ' ' + r.path + ' — ' + r.summary)
      }, null, 2);

      const caps = (boot.permissions && boot.permissions.capabilities) || {};
      const rows = [];
      for (const [k, v] of Object.entries(caps)) {
        if (k === 'codingAgents') continue;
        rows.push(`<div class="win-item"><div><strong>${k}</strong><div class="muted">${v.detail || ''}</div></div><span class="pill ${v.ok ? 'ok' : 'warn'}">${v.ok ? 'OK' : 'Attention'}</span></div>`);
      }
      if (boot.instructions.user && boot.instructions.user.length) {
        rows.push('<div style="margin-top:12px;"><strong>Recommended setup steps:</strong><ul>' + boot.instructions.user.map(s => `<li>${s}</li>`).join('') + '</ul></div>');
      }
      document.getElementById('permsList').innerHTML = rows.join('');
    }

    async function loadSettings() {
      const s = await api('/v1/agent/settings');
      document.getElementById('backendSelect').value = s.backend || 'coding_agent';
      document.getElementById('codingAgentModel').value = s.codingAgentModel || '';
      document.getElementById('quickModel').value = s.quickModel || '';
      document.getElementById('workspaceDir').value = s.workspaceDir || '';
      document.getElementById('interactionMode').value = s.interactionMode || 'end_user';
      document.getElementById('safetyMode').value = s.safetyMode || 'auto_with_guardrails';
      document.getElementById('timeoutSeconds').value = String(s.timeoutSeconds !== undefined ? s.timeoutSeconds : 0);
      document.getElementById('inactivityTimeoutSeconds').value = String(s.inactivityTimeoutSeconds !== undefined ? s.inactivityTimeoutSeconds : 0);
      document.getElementById('apiBaseURL').value = s.apiBaseURL || '';
      document.getElementById('apiModel').value = s.apiModel || '';
      document.getElementById('apiKeyEnvVar').value = s.apiKeyEnvVar || 'OPENAI_API_KEY';
      document.getElementById('sfxToggle').checked = !!s.soundEffectsEnabled;
      document.getElementById('voiceModeSelect').value = s.voiceMode || (s.voiceOutputEnabled ? 'actions' : 'off');
      document.getElementById('ttsEngineSelect').value = s.ttsEngine || 'auto';
      document.getElementById('ttsVoiceInput').value = s.ttsVoice || 'auto';
      document.getElementById('ttsSpeedSelect').value = String(s.ttsSpeed || 1);
      renderVoiceStatus(s.ttsStatus);

      const sel = document.getElementById('codingAgentSelect');
      sel.innerHTML = '';
      (s.detectedCodingAgents || []).forEach(a => {
        const opt = document.createElement('option');
        opt.value = a.id;
        opt.textContent = `${a.name} (${a.available ? 'installed' : 'not found'})`;
        sel.appendChild(opt);
      });
      sel.value = s.codingAgent || 'claude';
      document.getElementById('activeAgentPill').textContent =
        s.backend === 'api' ? ('API: ' + (s.apiModel || 'unconfigured')) : ('Agent: ' + (s.codingAgent || 'claude'));
    }

    async function saveSettings() {
      const payload = {
        backend: document.getElementById('backendSelect').value,
        codingAgent: document.getElementById('codingAgentSelect').value,
        codingAgentModel: document.getElementById('codingAgentModel').value.trim(),
        quickModel: document.getElementById('quickModel').value.trim(),
        workspaceDir: document.getElementById('workspaceDir').value.trim(),
        interactionMode: document.getElementById('interactionMode').value,
        safetyMode: document.getElementById('safetyMode').value,
        timeoutSeconds: parseInt(document.getElementById('timeoutSeconds').value || '0', 10),
        inactivityTimeoutSeconds: parseInt(document.getElementById('inactivityTimeoutSeconds').value || '0', 10),
        apiEnabled: document.getElementById('backendSelect').value === 'api',
        apiBaseURL: document.getElementById('apiBaseURL').value.trim(),
        apiModel: document.getElementById('apiModel').value.trim(),
        apiKeyEnvVar: document.getElementById('apiKeyEnvVar').value.trim(),
        soundEffectsEnabled: document.getElementById('sfxToggle').checked,
        voiceMode: document.getElementById('voiceModeSelect').value,
        ttsEngine: document.getElementById('ttsEngineSelect').value,
        ttsVoice: document.getElementById('ttsVoiceInput').value.trim() || 'auto',
        ttsSpeed: parseFloat(document.getElementById('ttsSpeedSelect').value || '1'),
      };
      await api('/v1/agent/settings', payload);
      document.getElementById('saveMsg').textContent = 'Saved.';
      document.getElementById('voiceMsg').textContent = 'Saved.';
      await loadSettings();
      setTimeout(() => {
        document.getElementById('saveMsg').textContent = '';
        document.getElementById('voiceMsg').textContent = '';
      }, 2000);
    }

    function renderVoiceStatus(st) {
      const box = document.getElementById('voiceStatusBox');
      if (!st) return;
      if (st.ready) {
        box.innerHTML = `<span class="pill ok">Ready: ${st.activeEngine}</span> `
          + `Piper: ${st.piper ? 'installed' : 'no'} · Kokoro: ${st.kokoro ? 'installed' : 'no'} · espeak-ng: ${st.espeakNg ? 'installed' : 'no'}`;
      } else {
        box.innerHTML = `<span class="pill warn">Not installed</span> ${st.setupHint || 'Run ./script/setup_tts.sh'}`;
      }
    }

    async function testVoice() {
      const res = await api('/v1/voice/test', {
        engine: document.getElementById('ttsEngineSelect').value,
        voice: document.getElementById('ttsVoiceInput').value.trim() || 'auto',
        speed: parseFloat(document.getElementById('ttsSpeedSelect').value || '1'),
      });
      if (res.status) renderVoiceStatus(res.status);
      document.getElementById('voiceMsg').textContent = res.summary || (res.ok ? 'Playing...' : 'Unavailable');
    }

    async function stopVoice() {
      await api('/v1/voice/stop', {});
      document.getElementById('voiceMsg').textContent = 'Stopped.';
    }

    async function loadWindows() {
      const res = await api('/v1/list_windows', { app: '' });
      const el = document.getElementById('windowList');
      if (!res.windows || !res.windows.length) {
        el.textContent = 'No Hyprland windows detected.';
        return;
      }
      el.innerHTML = '';
      res.windows.forEach(w => {
        const row = document.createElement('div');
        row.className = 'win-item';
        const info = document.createElement('div');
        const strong = document.createElement('strong');
        strong.textContent = w.title || w.bundleID;
        const sub = document.createElement('div');
        sub.className = 'muted';
        sub.textContent = `${w.bundleID} · ws ${w.workspace || '?'} · ${Math.round(w.frameAppKit.width)}x${Math.round(w.frameAppKit.height)}`;
        info.appendChild(strong);
        info.appendChild(sub);

        const actions = document.createElement('div');
        actions.className = 'row';
        const selBtn = document.createElement('button');
        selBtn.className = 'btn';
        selBtn.textContent = selectedWindowId === w.windowID ? 'Selected' : 'Select';
        selBtn.onclick = () => {
          selectedWindowId = w.windowID;
          document.getElementById('selectedWindowLabel').textContent = 'Target: ' + (w.title || w.bundleID);
          loadWindows();
        };
        const hiBtn = document.createElement('button');
        hiBtn.className = 'btn';
        hiBtn.textContent = 'Highlight';
        hiBtn.onclick = () => api('/v1/highlight_window', { window: w.windowID });
        actions.appendChild(selBtn);
        actions.appendChild(hiBtn);

        row.appendChild(info);
        row.appendChild(actions);
        el.appendChild(row);
      });
    }

    async function runPrompt(overridePrompt) {
      const prompt = (overridePrompt !== undefined ? overridePrompt : document.getElementById('promptInput').value).trim();
      if (!prompt) return;
      document.getElementById('agentOutput').textContent = 'Running: ' + prompt + '...';
      document.getElementById('followUps').innerHTML = '';
      const res = await api('/v1/agent/run', { prompt, selectedWindow: selectedWindowId });
      document.getElementById('agentOutput').textContent = JSON.stringify({
        ok: res.ok,
        status: res.status,
        summary: res.summary,
        tier: res.tier,
        timings: res.timings,
        steps: res.steps,
        warnings: res.warnings
      }, null, 2);
      const fu = document.getElementById('followUps');
      (res.suggestedActions || []).forEach(a => {
        const b = document.createElement('button');
        b.className = 'btn';
        b.textContent = a.title;
        b.onclick = () => {
          document.getElementById('promptInput').value = a.prompt;
          runPrompt(a.prompt);
        };
        fu.appendChild(b);
      });
    }

    async function cancelRun() {
      const res = await api('/v1/agent/cancel', {});
      document.getElementById('agentOutput').textContent = res.summary || 'Cancelled.';
    }

    async function resetSession() {
      const res = await api('/v1/agent/sessions/reset', {});
      document.getElementById('agentOutput').textContent = res.summary || 'Session reset.';
    }

    async function loadSkills() {
      const res = await api('/v1/agent/skills');
      const el = document.getElementById('skillsList');
      const skills = (res && res.skills) || [];
      if (!skills.length) {
        el.textContent = 'No learned skills yet. Aspi automatically learns repeatable desktop tasks after running them once.';
        return;
      }
      el.innerHTML = '';
      skills.forEach(s => {
        const row = document.createElement('div');
        row.className = 'win-item';
        const info = document.createElement('div');
        const strong = document.createElement('strong');
        strong.textContent = (s.pinned ? '★ ' : '') + (s.templatePattern || s.promptKey);
        const sub = document.createElement('div');
        sub.className = 'muted';
        const tools = (s.actions || []).map(a => a.tool).join(' → ');
        sub.textContent = `${tools} · hits: ${s.hitCount || 0}` + (s.templatePattern ? ` · example: "${s.examplePrompt}"` : '');
        info.appendChild(strong);
        info.appendChild(sub);

        const delBtn = document.createElement('button');
        delBtn.className = 'btn';
        delBtn.textContent = 'Delete';
        delBtn.onclick = async () => {
          await api('/v1/agent/skills/delete', { id: s.id });
          loadSkills();
        };
        row.appendChild(info);
        row.appendChild(delBtn);
        el.appendChild(row);
      });
    }

    async function clearSkills() {
      await api('/v1/agent/skills/clear', {});
      loadSkills();
    }

    async function refreshAll() {
      await Promise.all([loadBootstrap(), loadSettings(), loadWindows(), loadSkills()]);
    }

    document.getElementById('promptInput').addEventListener('keydown', (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') runPrompt();
    });

    refreshAll();
  </script>
</body>
</html>
"""
