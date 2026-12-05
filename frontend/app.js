/* NullSignal dashboard — dependency-free live reads.
 * Every on-chain value comes from the configured RPCs. The simulated preview is clearly
 * labelled and never mixes with live data.
 */
(() => {
  'use strict';

  const STORAGE_KEY = 'nullsignal.config.v1';
  const ZERO = '0x0000000000000000000000000000000000000000';

  const CHAINS = {
    lasna: {
      key: 'lasna',
      id: 5318007,
      hex: '0x512577',
      name: 'Reactive Lasna',
      rpc: 'https://lasna-rpc.rnk.dev/',
      explorer: 'https://lasna.reactscan.net',
      currency: { name: 'lREACT', symbol: 'lREACT', decimals: 18 },
      chip: 'chip-lasna',
      short: 'Lasna',
    },
    base: {
      key: 'base',
      id: 84532,
      hex: '0x14a34',
      name: 'Base Sepolia',
      rpc: 'https://sepolia.base.org',
      explorer: 'https://sepolia.basescan.org',
      currency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
      chip: 'chip-base',
      short: 'Base',
    },
  };

  const SELECTORS = {
    owner: '0x8da5cb5b',
    stale: '0xeda3640e',
    lastHeartbeatAt: '0x7d4f5298',
    heartbeatTimeout: '0x7bca38be',
    lastNonce: '0x52631ab4',
    recoveryCount: '0x010a623c',
    callbackSequence: '0x4fa459a2',
    callbackRecipient: '0xeddbb297',
    paused: '0x5c975abb',
    lastCallbackSequence: '0xee2f2486',
    lastTransitionAt: '0xb7452dd5',
    actionCount: '0x29da5738',
    reassertState: '0xb50b4251',
  };

  const TOPICS = {
    heartbeat: '0x8732f8fe59e53e862fe14f49bea4499988c10c30addd11b793006ffd438ce271',
    heartbeatReceived: '0x67407dc145b498af0d6ed939eb667182516b9841c2f42dbda23cca5735e3c510',
    staleDetected: '0x822fa359e6cf739c1a7a679a3ae85a6b1722f0c20b37f5c976bc136169af0843',
    recoveryHeartbeat: '0x38f86ff7029bafee932042d00ede3307644d4effbf879bd8544d63b23503cc3b',
    reactiveResumed: '0xc18d59353f4d9a5a26b5ce9502815f2122c73f1eb8618c467cd9b25c8d4e4c41',
    pauseRequested: '0x639d3bf4385f4ca7f4c7ad46f4f665605fe50d5a42f7abed3faf0e486b4aa5cb',
    resumeRequested: '0x98f1b77d939319f1d6e4df7a1f83b0451c90d81ea835d41d2fd0abc8a138b553',
    stateReasserted: '0xc4bea22ffbadaf47c403dae27696b5782e92ebb16d1da647b7feae71ada3a727',
    recipientUpdated: '0x6350dbc021cb33b2a12033ebb5b76e5254ad8ae5e9b116901b8c93cf259067b9',
    timeoutUpdated: '0x64e0f9e7b1e5e1254a0445da935ece7189c1969de4af655dd82c0cdd3a7fbd3d',
    destPaused: '0xb872ef7f04d21fceea20070a11ae7a5121b8d1d36d28543977a40a0ac17b6671',
    destResumed: '0xea3987fa0fdd892339c46a6195caf1877f8b8b262022359f0ba77ba2ad7f05e2',
    protectedAction: '0x217eee616da35d680fc92efc21928d58a93f6b106039410e94d907b707efadb9',
  };

  const REACTIVE_TOPICS = [
    TOPICS.pauseRequested,
    TOPICS.resumeRequested,
    TOPICS.stateReasserted,
    TOPICS.staleDetected,
    TOPICS.recoveryHeartbeat,
    TOPICS.reactiveResumed,
    TOPICS.heartbeatReceived,
    TOPICS.recipientUpdated,
    TOPICS.timeoutUpdated,
  ];
  const DEST_TOPICS = [TOPICS.destPaused, TOPICS.destResumed, TOPICS.protectedAction];
  const EMITTER_TOPICS = [TOPICS.heartbeat];

  const DEFAULT_CONFIG = {
    lasnaRpc: CHAINS.lasna.rpc,
    baseRpc: CHAINS.base.rpc,
    reactive: '',
    destination: '',
    emitter: '',
    lookback: 20000,
  };

  const state = {
    config: loadConfig(),
    snapshot: null,
    events: [],
    filter: 'all',
    loading: false,
    preview: null,
    timelineError: null,
    lastUpdated: null,
    wallet: { account: null, chainId: null, tx: null },
  };

  const blockTsCache = new Map();

  // ---------------------------------------------------------------------------
  // DOM helpers
  // ---------------------------------------------------------------------------

  const $ = (id) => document.getElementById(id);
  const esc = (value) =>
    String(value == null ? '' : value).replace(/[&<>"']/g, (ch) => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;',
    }[ch]));

  function setText(id, text) {
    const el = $(id);
    if (el) el.textContent = text;
  }

  function setHtml(id, html) {
    const el = $(id);
    if (el) el.innerHTML = html;
  }

  function toast(message, isError = false) {
    const el = $('toast');
    if (!el) return;
    el.textContent = message;
    el.classList.toggle('is-error', isError);
    el.classList.remove('hidden');
    clearTimeout(toast._timer);
    toast._timer = setTimeout(() => el.classList.add('hidden'), 6500);
  }

  // ---------------------------------------------------------------------------
  // Config
  // ---------------------------------------------------------------------------

  function loadConfig() {
    let stored = {};
    try {
      stored = JSON.parse(localStorage.getItem(STORAGE_KEY) || '{}') || {};
    } catch (_) {
      stored = {};
    }
    return {
      lasnaRpc: typeof stored.lasnaRpc === 'string' && stored.lasnaRpc ? stored.lasnaRpc : DEFAULT_CONFIG.lasnaRpc,
      baseRpc: typeof stored.baseRpc === 'string' && stored.baseRpc ? stored.baseRpc : DEFAULT_CONFIG.baseRpc,
      reactive: normalizeAddress(stored.reactive),
      destination: normalizeAddress(stored.destination),
      emitter: normalizeAddress(stored.emitter),
      lookback: clampLookback(stored.lookback),
    };
  }

  function saveConfig(cfg) {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(cfg));
    } catch (_) {
      /* storage may be unavailable; the app still works for this session */
    }
  }

  function clampLookback(value) {
    const n = Number(value);
    if (!Number.isFinite(n)) return DEFAULT_CONFIG.lookback;
    return Math.min(200000, Math.max(100, Math.round(n)));
  }

  function normalizeAddress(value) {
    if (typeof value !== 'string') return '';
    const v = value.trim().toLowerCase();
    return /^0x[0-9a-f]{40}$/.test(v) ? v : '';
  }

  function isAddress(value) {
    return /^0x[0-9a-fA-F]{40}$/.test(String(value || '').trim());
  }

  function isZeroAddress(value) {
    return !value || value.toLowerCase() === ZERO;
  }

  // ---------------------------------------------------------------------------
  // RPC
  // ---------------------------------------------------------------------------

  async function rpcFetch(url, payload) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 15000);
    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'content-type': 'application/json', accept: 'application/json' },
        body: JSON.stringify(payload),
        signal: controller.signal,
      });
      if (!response.ok) throw new Error(`RPC HTTP ${response.status}`);
      return await response.json();
    } catch (error) {
      if (error && error.name === 'AbortError') throw new Error('RPC request timed out');
      throw error;
    } finally {
      clearTimeout(timer);
    }
  }

  async function batch(url, calls) {
    const payload = calls.map((call, id) => ({
      jsonrpc: '2.0',
      id,
      method: call.method,
      params: call.params,
    }));
    const json = await rpcFetch(url, payload);
    if (!Array.isArray(json)) {
      throw new Error((json && json.error && json.error.message) || 'RPC returned a non-batch response');
    }
    const out = new Array(calls.length);
    for (const item of json) {
      if (!item || typeof item.id !== 'number') continue;
      out[item.id] = item.error ? { error: item.error } : item.result;
    }
    return out;
  }

  function rpcCall(to, data) {
    return { method: 'eth_call', params: [{ to, data }, 'latest'] };
  }

  function resultValue(result) {
    if (result == null || result.error) return null;
    if (typeof result !== 'string' || result === '0x') return null;
    return result;
  }

  function asBig(value) {
    if (value == null) return null;
    try {
      return BigInt(value);
    } catch (_) {
      return null;
    }
  }

  function asAddress(value) {
    if (typeof value !== 'string' || value.length < 42) return null;
    return '0x' + value.slice(-40).toLowerCase();
  }

  function asBool(value) {
    const n = asBig(value);
    return n == null ? null : n !== 0n;
  }

  function chainOf(result) {
    const n = asBig(result);
    return n == null ? null : n;
  }

  function blockTimestampOf(block) {
    if (!block || typeof block !== 'object') return null;
    return asBig(block.timestamp);
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  function unconfigured(what) {
    return { ok: false, unconfigured: true, error: `${what} address not configured.` };
  }

  async function fetchReactive(cfg) {
    const to = cfg.reactive;
    const results = await batch(cfg.lasnaRpc, [
      rpcCall(to, SELECTORS.stale),
      rpcCall(to, SELECTORS.lastHeartbeatAt),
      rpcCall(to, SELECTORS.heartbeatTimeout),
      rpcCall(to, SELECTORS.lastNonce),
      rpcCall(to, SELECTORS.recoveryCount),
      rpcCall(to, SELECTORS.callbackSequence),
      rpcCall(to, SELECTORS.callbackRecipient),
      rpcCall(to, SELECTORS.owner),
      { method: 'eth_chainId', params: [] },
      { method: 'eth_blockNumber', params: [] },
      { method: 'eth_getBlockByNumber', params: ['latest', false] },
    ]);

    if (!resultValue(results[0])) {
      const reason = results[0] && results[0].error && results[0].error.message;
      throw new Error(reason || 'stale() read failed; is the Reactive address correct?');
    }

    const chainId = chainOf(results[8]);
    const warning =
      chainId != null && chainId !== BigInt(CHAINS.lasna.id)
        ? `RPC reports chain ${chainId}; expected Lasna ${CHAINS.lasna.id}.`
        : null;

    return {
      ok: true,
      address: to,
      chainId,
      warning,
      stale: asBool(results[0]),
      lastHeartbeatAt: asBig(resultValue(results[1])),
      heartbeatTimeout: asBig(resultValue(results[2])),
      lastNonce: asBig(resultValue(results[3])),
      recoveryCount: asBig(resultValue(results[4])),
      callbackSequence: asBig(resultValue(results[5])),
      callbackRecipient: asAddress(resultValue(results[6])),
      owner: asAddress(resultValue(results[7])),
      blockNumber: asBig(results[9]),
      blockTimestamp: blockTimestampOf(results[10]),
    };
  }

  async function fetchBase(cfg) {
    const to = cfg.destination;
    const results = await batch(cfg.baseRpc, [
      rpcCall(to, SELECTORS.paused),
      rpcCall(to, SELECTORS.lastCallbackSequence),
      rpcCall(to, SELECTORS.lastTransitionAt),
      rpcCall(to, SELECTORS.actionCount),
      { method: 'eth_chainId', params: [] },
      { method: 'eth_blockNumber', params: [] },
      { method: 'eth_getBlockByNumber', params: ['latest', false] },
    ]);

    if (!resultValue(results[0])) {
      const reason = results[0] && results[0].error && results[0].error.message;
      throw new Error(reason || 'paused() read failed; is the destination address correct?');
    }

    const chainId = chainOf(results[4]);
    const warning =
      chainId != null && chainId !== BigInt(CHAINS.base.id)
        ? `RPC reports chain ${chainId}; expected Base Sepolia ${CHAINS.base.id}.`
        : null;

    return {
      ok: true,
      address: to,
      chainId,
      warning,
      paused: asBool(results[0]),
      lastCallbackSequence: asBig(resultValue(results[1])),
      lastTransitionAt: asBig(resultValue(results[2])),
      actionCount: asBig(resultValue(results[3])),
      blockNumber: asBig(results[5]),
      blockTimestamp: blockTimestampOf(results[6]),
    };
  }

  async function safely(fn) {
    try {
      return await fn();
    } catch (error) {
      return { ok: false, error: error && error.message ? error.message : String(error) };
    }
  }

  // ---------------------------------------------------------------------------
  // Timeline
  // ---------------------------------------------------------------------------

  async function getLogsChunked(url, filter, fromBlock, toBlock) {
    const events = [];
    const chunk = 10000;
    let placed = 0;
    for (let start = fromBlock; start <= toBlock && placed < 20; start += chunk) {
      const end = Math.min(toBlock, start + chunk - 1);
      const results = await batch(url, [
        {
          method: 'eth_getLogs',
          params: [
            {
              ...filter,
              fromBlock: '0x' + start.toString(16),
              toBlock: '0x' + end.toString(16),
            },
          ],
        },
      ]);
      if (!results[0] || results[0].error) {
        throw new Error((results[0] && results[0].error && results[0].error.message) || 'eth_getLogs failed');
      }
      if (Array.isArray(results[0])) events.push(...results[0]);
      placed += 1;
    }
    return events;
  }

  function decodeEvent(log, chainKey) {
    const topic0 = (log.topics && log.topics[0] ? log.topics[0] : '').toLowerCase();
    const data = typeof log.data === 'string' && log.data !== '0x' ? log.data.slice(2) : '';
    const word = (index) => {
      const slice = data.slice(index * 64, (index + 1) * 64);
      return slice.length === 64 ? BigInt('0x' + slice) : null;
    };
    const topic = (index) => {
      const t = log.topics && log.topics[index];
      return t ? BigInt(t) : null;
    };
    const base = {
      chainKey,
      address: log.address,
      block: asBig(log.blockNumber),
      logIndex: asBig(log.logIndex),
      txHash: log.transactionHash || null,
      ts: null,
      eventTs: null,
      tone: 'muted',
      kind: 'intent',
      name: 'Event',
      detail: '',
      sample: false,
    };

    switch (topic0) {
      case TOPICS.heartbeat:
        return { ...base, kind: 'liveness', tone: 'ok', name: 'Heartbeat', detail: `nonce #${word(0)}` };
      case TOPICS.heartbeatReceived:
        return {
          ...base,
          kind: 'liveness',
          tone: 'ok',
          name: 'Heartbeat accepted',
          detail: `nonce #${topic(1)}`,
        };
      case TOPICS.staleDetected:
        return {
          ...base,
          kind: 'liveness',
          tone: 'warn',
          name: 'Silence detected',
          eventTs: word(0),
          detail: 'heartbeat aged past the timeout',
        };
      case TOPICS.recoveryHeartbeat:
        return {
          ...base,
          kind: 'liveness',
          tone: 'warn',
          name: 'Recovery heartbeat',
          detail: `recovery ${word(0)}/2 · nonce #${topic(1)}`,
        };
      case TOPICS.pauseRequested:
        return {
          ...base,
          kind: 'intent',
          tone: 'warn',
          name: 'Pause requested',
          seq: word(1),
          detail: `pause requested · seq ${word(1)} · gas ${word(0)}`,
        };
      case TOPICS.resumeRequested:
        return {
          ...base,
          kind: 'intent',
          tone: 'warn',
          name: 'Resume requested',
          seq: word(1),
          detail: `resume requested · seq ${word(1)} · gas ${word(0)}`,
        };
      case TOPICS.stateReasserted:
        return {
          ...base,
          kind: 'intent',
          tone: 'warn',
          name: 'State reasserted',
          seq: word(0),
          detail: `reasserted ${topic(1) === 1n ? 'PAUSE' : 'RESUME'} · seq ${word(0)}`,
        };
      case TOPICS.reactiveResumed:
        return {
          ...base,
          kind: 'intent',
          tone: 'ok',
          name: 'Reactive resumed',
          eventTs: word(0),
          detail: 'two recovery heartbeats accepted; resume requested',
        };
      case TOPICS.recipientUpdated:
        return { ...base, kind: 'intent', tone: 'muted', name: 'Recipient updated', detail: 'callback destination changed' };
      case TOPICS.timeoutUpdated:
        return {
          ...base,
          kind: 'intent',
          tone: 'muted',
          name: 'Timeout updated',
          detail: `${word(0)}s → ${word(1)}s`,
        };
      case TOPICS.destPaused:
        return {
          ...base,
          kind: 'destination',
          tone: 'paused',
          name: 'Destination paused',
          eventTs: word(1),
          seq: word(0),
          detail: `isPaused() = true · seq ${word(0)}`,
        };
      case TOPICS.destResumed:
        return {
          ...base,
          kind: 'destination',
          tone: 'ok',
          name: 'Destination resumed',
          eventTs: word(1),
          seq: word(0),
          detail: `isPaused() = false · seq ${word(0)}`,
        };
      case TOPICS.protectedAction:
        return {
          ...base,
          kind: 'destination',
          tone: 'ok',
          name: 'Protected action',
          detail: `protected action #${word(0)}`,
        };
      default:
        return null;
    }
  }

  async function fetchTimeline(cfg, snapshot) {
    const jobs = [];
    const lookback = clampLookback(cfg.lookback);

    if (isAddress(cfg.reactive) && snapshot.lasna && snapshot.lasna.blockNumber != null) {
      const latest = Number(snapshot.lasna.blockNumber);
      jobs.push({
        url: cfg.lasnaRpc,
        chainKey: 'lasna',
        filter: { address: cfg.reactive, topics: [REACTIVE_TOPICS] },
        latest,
      });
    }
    if (isAddress(cfg.destination) && snapshot.base && snapshot.base.blockNumber != null) {
      const latest = Number(snapshot.base.blockNumber);
      jobs.push({
        url: cfg.baseRpc,
        chainKey: 'base',
        filter: { address: cfg.destination, topics: [DEST_TOPICS] },
        latest,
      });
    }
    if (isAddress(cfg.emitter) && snapshot.base && snapshot.base.blockNumber != null) {
      const latest = Number(snapshot.base.blockNumber);
      jobs.push({
        url: cfg.baseRpc,
        chainKey: 'base',
        filter: { address: cfg.emitter, topics: [EMITTER_TOPICS] },
        latest,
      });
    }

    if (!jobs.length) return [];

    const errors = [];
    const decoded = [];
    const results = await Promise.allSettled(
      jobs.map((job) =>
        getLogsChunked(job.url, job.filter, Math.max(0, job.latest - lookback), job.latest),
      ),
    );

    results.forEach((result, index) => {
      const job = jobs[index];
      if (result.status === 'rejected') {
        errors.push(`${CHAINS[job.chainKey].short}: ${result.reason && result.reason.message ? result.reason.message : result.reason}`);
        return;
      }
      for (const log of result.value) {
        const event = decodeEvent(log, job.chainKey);
        if (event) decoded.push(event);
      }
    });

    // Block numbers are only comparable within one chain. Cap each chain separately, then
    // order the merged view by each event's own block timestamp after hydration.
    const byChain = new Map();
    for (const event of decoded) {
      if (!byChain.has(event.chainKey)) byChain.set(event.chainKey, []);
      byChain.get(event.chainKey).push(event);
    }

    const perChainCap = Math.max(40, Math.floor(160 / Math.max(1, byChain.size)));
    const selected = [];
    for (const events of byChain.values()) {
      events.sort((a, b) => {
        const blockA = a.block == null ? -1n : a.block;
        const blockB = b.block == null ? -1n : b.block;
        if (blockA !== blockB) return blockA < blockB ? -1 : 1;
        return Number(a.logIndex == null ? 0n : a.logIndex) - Number(b.logIndex == null ? 0n : b.logIndex);
      });
      selected.push(...events.slice(-perChainCap));
    }

    await hydrateBlockTimestamps(selected);

    const timestamped = selected.filter((event) => event.ts != null);
    const unknown = selected.filter((event) => event.ts == null);

    timestamped.sort((a, b) => {
      const tsA = Number(a.ts);
      const tsB = Number(b.ts);
      if (tsA !== tsB) return tsA - tsB;
      // Equal timestamps: use block/log order inside a chain. Across chains, use a stable
      // chain-key tiebreak instead of comparing unrelated block numbers.
      if (a.chainKey === b.chainKey) {
        const blockA = a.block == null ? -1n : a.block;
        const blockB = b.block == null ? -1n : b.block;
        if (blockA !== blockB) return blockA < blockB ? -1 : 1;
        return Number(a.logIndex == null ? 0n : a.logIndex) - Number(b.logIndex == null ? 0n : b.logIndex);
      }
      return a.chainKey < b.chainKey ? -1 : a.chainKey > b.chainKey ? 1 : 0;
    });

    if (!decoded.length && errors.length) {
      throw new Error(errors.join(' · '));
    }
    state.timelineError = errors.length ? errors.join(' · ') : null;
    return timestamped.concat(unknown);
  }

  async function hydrateBlockTimestamps(events) {
    const needed = new Map();
    for (const event of events) {
      if (event.block == null) continue;
      const key = `${event.chainKey}:${event.block}`;
      if (blockTsCache.has(key)) continue;
      if (!needed.has(event.chainKey)) needed.set(event.chainKey, new Set());
      needed.get(event.chainKey).add(event.block);
    }

    await Promise.all(
      [...needed.entries()].map(async ([chainKey, blocks]) => {
        const numbers = [...blocks];
        const url = chainKey === 'lasna' ? state.config.lasnaRpc : state.config.baseRpc;
        for (let offset = 0; offset < numbers.length; offset += 40) {
          const chunk = numbers.slice(offset, offset + 40);
          const calls = chunk.map((block) => ({
            method: 'eth_getBlockByNumber',
            params: ['0x' + block.toString(16), false],
          }));
          try {
            const results = await batch(url, calls);
            chunk.forEach((block, index) => {
              const ts = blockTimestampOf(results[index]);
              if (ts != null) blockTsCache.set(`${chainKey}:${block}`, ts);
            });
          } catch (_) {
            /* timestamps are optional; those events stay in the unknown-time group */
          }
        }
      }),
    );

    for (const event of events) {
      if (event.block == null) continue;
      const cached = blockTsCache.get(`${event.chainKey}:${event.block}`);
      if (cached != null) event.ts = cached;
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh
  // ---------------------------------------------------------------------------

  let refreshInFlight = false;

  async function refresh({ silent = false } = {}) {
    if (refreshInFlight) return;
    if (state.preview) exitPreview({ silent: true });
    if (!silent) state.timelineError = null;

    const cfg = state.config;
    const reactiveConfigured = isAddress(cfg.reactive);
    const destinationConfigured = isAddress(cfg.destination);

    if (!reactiveConfigured && !destinationConfigured) {
      state.snapshot = null;
      state.events = [];
      state.loading = false;
      state.lastUpdated = Date.now();
      renderAll();
      return;
    }

    refreshInFlight = true;
    state.loading = true;
    renderStatus();

    const [lasna, base] = await Promise.all([
      reactiveConfigured ? safely(() => fetchReactive(cfg)) : Promise.resolve(unconfigured('Reactive')),
      destinationConfigured ? safely(() => fetchBase(cfg)) : Promise.resolve(unconfigured('Destination')),
    ]);

    state.snapshot = { lasna, base, config: cfg, fetchedAt: Date.now() };
    state.lastUpdated = Date.now();
    state.loading = false;
    state.events = [];
    renderAll();
    renderStatus();

    try {
      state.events = await fetchTimeline(cfg, state.snapshot);
    } catch (error) {
      state.events = [];
      state.timelineError = error && error.message ? error.message : String(error);
    }
    renderTimeline();
    renderStatus();
    refreshInFlight = false;
  }

  // ---------------------------------------------------------------------------
  // Derivations
  // ---------------------------------------------------------------------------

  function ageSeconds(snapshot) {
    if (!snapshot || !snapshot.lasna || !snapshot.lasna.ok) return null;
    const now = snapshot.lasna.blockTimestamp;
    const last = snapshot.lasna.lastHeartbeatAt;
    if (now == null || last == null) return null;
    const age = Number(now - last);
    return Number.isFinite(age) ? Math.max(0, age) : null;
  }

  function computeVerdict(snapshot) {
    const lasna = snapshot && snapshot.lasna;
    const base = snapshot && snapshot.base;
    const missing = (side) => !side || side.unconfigured;

    if (!snapshot || missing(lasna) || missing(base)) {
      return {
        level: 'muted',
        title: 'Configure the contracts to begin',
        body:
          'Add the Reactive and destination addresses in Settings. Nothing is inferred from a requested callback alone.',
        meta: [],
      };
    }

    if (!lasna.ok || !base.ok) {
      const reasons = [lasna.error, base.error].filter(Boolean).join(' · ');
      return {
        level: 'bad',
        title: 'Read error — cannot compare requested and observed state',
        body:
          `${reasons || 'One or both RPC reads failed.'} The dashboard will not guess a callback outcome; check the RPC, addresses, and chain selection.`,
        meta: [],
      };
    }

    const stale = lasna.stale === true;
    const paused = base.paused === true;
    const req = lasna.callbackSequence == null ? 0n : lasna.callbackSequence;
    const obs = base.lastCallbackSequence == null ? 0n : base.lastCallbackSequence;
    const pending = req > obs;

    const meta = [
      { text: stale ? 'intent: PAUSE' : 'intent: LIVE', cls: stale ? 'chip-warn' : 'chip-ok' },
      { text: `requested seq ${req}`, cls: '' },
      { text: `applied seq ${obs}`, cls: '' },
    ];
    if (pending) meta.push({ text: 'newer request not observed', cls: 'chip-warn' });
    if (isZeroAddress(lasna.callbackRecipient)) meta.push({ text: 'recipient not set', cls: 'chip-bad' });

    if (stale !== paused) {
      if (stale) {
        return {
          level: 'bad',
          title: 'Divergence: pause requested, destination is still live',
          body:
            'The Reactive contract recorded a stale episode and requested a pause, but Base Sepolia still reports isPaused() = false. A request is not a confirmation. Check the bridge/proxy path, callback gas, and destination debt before reasserting.',
          meta,
        };
      }
      return {
        level: 'bad',
        title: 'Divergence: destination is still paused, but Reactive wants it live',
        body:
          'Base Sepolia reports isPaused() = true while the Reactive contract is not stale. The protective action outlived the intent. Inspect the latest resume callback before reasserting.',
        meta,
      };
    }

    if (stale) {
      return {
        level: 'warn',
        title: 'Destination is paused — intent and observation agree',
        body:
          'Silence crossed the timeout and isPaused() is true on Base Sepolia. The protective action is confirmed by a destination read, not merely by a callback request.',
        meta,
      };
    }

    if (pending) {
      return {
        level: 'warn',
        title: 'Destination is live, but a newer callback has not been observed',
        body: `The service is not paused, so there is no protective-action failure right now. Reactive has requested sequence ${req}, while the destination has applied ${obs}. The newest callback may be in flight, or it may have failed.`,
        meta,
      };
    }

    return {
      level: 'ok',
      title: 'No divergence — destination is live',
      body:
        'The heartbeat is inside its timeout and the destination reports isPaused() = false. Requested and observed states agree.',
      meta,
    };
  }

  function computeStage(snapshot) {
    if (!snapshot || !snapshot.lasna || !snapshot.lasna.ok || !snapshot.base || !snapshot.base.ok) {
      return { active: -1, divergent: false };
    }
    const stale = snapshot.lasna.stale === true;
    const paused = snapshot.base.paused === true;
    const recovery = Number(snapshot.lasna.recoveryCount == null ? 0n : snapshot.lasna.recoveryCount);
    const seq = snapshot.lasna.callbackSequence == null ? 0n : snapshot.lasna.callbackSequence;
    const observed = snapshot.base.lastCallbackSequence == null ? 0n : snapshot.base.lastCallbackSequence;

    if (stale && !paused) return { active: 1, divergent: true };
    if (stale && paused) return { active: recovery > 0 ? 3 : 2, divergent: false };
    if (!stale && paused) return { active: 2, divergent: true };
    if (seq > 0n && observed > 0n) return { active: 4, divergent: false };
    return { active: 0, divergent: false };
  }

  // ---------------------------------------------------------------------------
  // Rendering
  // ---------------------------------------------------------------------------

  function renderAll() {
    renderStatus();
    renderVerdict();
    renderFacts();
    renderFlow();
    renderDeployment();
    renderWallet();
    renderTimeline();
    setText(
      'lastUpdated',
      state.lastUpdated
        ? `${state.preview ? 'Preview rendered' : 'Last refresh'} ${new Date(state.lastUpdated).toLocaleTimeString()}`
        : 'No refresh yet.',
    );
  }

  function renderStatus() {
    const pill = $('statusPill');
    if (!pill) return;
    pill.className = 'pill';
    if (state.preview) {
      pill.classList.add('pill-preview');
      pill.textContent = 'Preview (simulated)';
      return;
    }
    if (state.loading) {
      pill.classList.add('pill-warn');
      pill.textContent = 'Loading…';
      return;
    }
    const snap = state.snapshot;
    if (!snap) {
      pill.classList.add('pill-muted');
      pill.textContent = 'Not configured';
      return;
    }
    const anyUnconfigured = (snap.lasna && snap.lasna.unconfigured) || (snap.base && snap.base.unconfigured);
    if (anyUnconfigured) {
      pill.classList.add('pill-muted');
      pill.textContent = 'Partially configured';
      return;
    }
    const anyError = (snap.lasna && !snap.lasna.ok) || (snap.base && !snap.base.ok);
    if (snap.lasna && snap.lasna.warning) {
      pill.classList.add('pill-warn');
      pill.textContent = 'Chain mismatch';
      return;
    }
    if (anyError) {
      pill.classList.add('pill-bad');
      pill.textContent = 'Read error';
      return;
    }
    pill.classList.add('pill-live');
    pill.textContent = 'Live reads';
  }

  function renderVerdict() {
    const verdict = computeVerdict(state.snapshot);
    const box = $('verdict');
    if (box) box.className = `verdict verdict-${verdict.level}`;

    setText('verdictTitle', verdict.title);
    setText('verdictBody', verdict.body);
    setHtml(
      'verdictMeta',
      verdict.meta.map((m) => `<span class="chip ${esc(m.cls)}">${esc(m.text)}</span>`).join(''),
    );
    updateReassert();
  }

  function renderFacts() {
    const snap = state.snapshot;
    const preview = Boolean(state.preview);

    // Liveness
    const liveCard = $('factLiveness');
    const lasna = snap && snap.lasna;
    if (!lasna || !lasna.ok) {
      setClass(liveCard, 'fact is-error', !preview && lasna && !lasna.unconfigured && lasna.error);
      setText('liveState', preview ? 'Sample' : 'Unknown');
      $('liveDot').className = 'dot dot-muted';
      setText('liveLast', '—');
      setText('liveAge', '—');
      setText('liveTimeout', '—');
      setText('liveNonce', '—');
      setText('livenessError', preview ? '' : (lasna && lasna.error) || '');
    } else {
      setClass(liveCard, 'fact', false);
      const age = ageSeconds(snap);
      const timeout = lasna.heartbeatTimeout == null ? null : Number(lasna.heartbeatTimeout);
      const healthy = age != null && timeout != null ? age < timeout : null;
      setText('liveState', healthy == null ? 'Unknown' : healthy ? 'Healthy' : 'Stale — silence detected');
      $('liveDot').className = `dot ${healthy == null ? 'dot-muted' : healthy ? 'dot-ok' : 'dot-warn'}`;
      setText('liveLast', fmtTime(lasna.lastHeartbeatAt));
      setText('liveAge', age == null ? '—' : fmtDuration(age));
      setText('liveTimeout', timeout == null ? '—' : fmtDuration(timeout));
      setText('liveNonce', lasna.lastNonce == null ? '—' : `#${lasna.lastNonce}`);
      setText('livenessError', preview ? '' : lasna.warning || '');
    }
    setText(
      'liveSource',
      isAddress(state.config.emitter) && !preview
        ? `MVP simulated source · ${shortAddr(state.config.emitter)}`
        : 'MVP simulated source',
    );

    // Intent
    const intentCard = $('factIntent');
    if (!lasna || !lasna.ok) {
      setClass(intentCard, 'fact is-error', !preview && lasna && !lasna.unconfigured && lasna.error);
      setText('intentAction', '—');
      setText('intentStale', '—');
      setText('intentSeq', '—');
      setText('intentRecovery', '—');
      setText('intentRecipient', '—');
      setText('intentError', preview ? '' : (lasna && lasna.error) || '');
    } else {
      setClass(intentCard, 'fact', false);
      setText('intentAction', lasna.stale ? 'PAUSE' : 'LIVE');
      setText('intentStale', lasna.stale ? 'true' : 'false');
      setText('intentSeq', lasna.callbackSequence == null ? '—' : String(lasna.callbackSequence));
      setText(
        'intentRecovery',
        lasna.recoveryCount == null ? '—' : `${lasna.recoveryCount}/2`,
      );
      setText(
        'intentRecipient',
        isZeroAddress(lasna.callbackRecipient) ? 'not set' : shortAddr(lasna.callbackRecipient),
      );
      $('intentRecipient').title = lasna.callbackRecipient || '';
      setText('intentError', preview ? '' : lasna.warning || '');
    }

    // Actual destination
    const actualCard = $('factActual');
    const base = snap && snap.base;
    if (!base || !base.ok) {
      setClass(actualCard, 'fact is-error', !preview && base && !base.unconfigured && base.error);
      setText('actualState', preview ? 'Sample' : 'Unknown');
      $('actualDot').className = 'dot dot-muted';
      setText('actualPaused', '—');
      setText('actualSeq', '—');
      setText('actualTransition', '—');
      setText('actualActions', '—');
      setText('actualError', preview ? '' : (base && base.error) || '');
    } else {
      setClass(actualCard, 'fact', false);
      setText('actualState', base.paused ? 'PAUSED' : 'UNPAUSED');
      $('actualDot').className = `dot ${base.paused ? 'dot-paused' : 'dot-ok'}`;
      setText('actualPaused', base.paused ? 'true' : 'false');
      setText('actualSeq', base.lastCallbackSequence == null ? '—' : String(base.lastCallbackSequence));
      setText('actualTransition', base.lastTransitionAt == null || base.lastTransitionAt === 0n ? 'never' : fmtTime(base.lastTransitionAt));
      setText('actualActions', base.actionCount == null ? '—' : String(base.actionCount));
      setText('actualError', preview ? '' : base.warning || '');
    }
  }

  function setClass(el, className, shouldAdd) {
    if (!el) return;
    if (shouldAdd) el.className = className;
    else if (className === 'fact') el.className = 'fact';
  }

  function renderFlow() {
    const stage = computeStage(state.snapshot);
    const steps = document.querySelectorAll('#flowSteps li');
    steps.forEach((li, index) => {
      li.classList.remove('is-active', 'is-done', 'is-divergent');
      if (stage.active < 0) return;
      if (stage.divergent && index === stage.active) li.classList.add('is-divergent', 'is-active');
      else if (index < stage.active) li.classList.add('is-done');
      else if (index === stage.active) li.classList.add('is-active');
    });

    let summary = 'Unconfigured — set the contract addresses.';
    if (state.preview) summary = 'Simulated scenario — not chain state.';
    else if (state.snapshot && stage.active >= 0) {
      const labels = [
        'Healthy — heartbeat inside timeout.',
        'Pause requested — destination not yet confirmed.',
        'Destination paused — observed on Base Sepolia.',
        'Recovering — one of two heartbeats accepted.',
        'Resumed — destination read back as live.',
      ];
      summary = stage.divergent ? 'Divergence — intent and observed state disagree.' : labels[stage.active];
    }
    setText('flowSummary', summary);
  }

  function renderDeployment() {
    const cfg = state.config;
    setHtml('depReactive', addrHtml('lasna', cfg.reactive));
    setHtml('depDestination', addrHtml('base', cfg.destination));
    setHtml('depEmitter', addrHtml('base', cfg.emitter));
  }

  function addrHtml(chainKey, address) {
    if (!isAddress(address)) return '<span class="muted">Not configured</span>';
    const url = `${CHAINS[chainKey].explorer}/address/${address}`;
    return `<a href="${esc(url)}" target="_blank" rel="noopener">${esc(address)}</a>`;
  }

  function chainLabel(chainId) {
    if (!chainId) return 'an unknown network';
    const found = Object.values(CHAINS).find((c) => c.hex.toLowerCase() === String(chainId).toLowerCase());
    return found ? found.name : `chain ${chainId}`;
  }

  function walletErrorMessage(error) {
    const code = error && error.code;
    const raw =
      (error && error.message) ||
      (typeof error === 'string' ? error : '') ||
      'Unknown wallet error';
    if (code === 4001) return 'Request rejected in the wallet.';
    if (code === -32002) return 'A wallet request is already pending. Open the wallet and finish it.';
    if (code === 4902) return 'The wallet does not recognize the requested chain.';
    if (code === 4901) return 'The wallet is disconnected from the requested chain.';
    return raw;
  }

  function txHint() {
    const tx = state.wallet.tx;
    if (!tx || !tx.hash) return '';
    if (tx.status === 'submitted') return ` Pending ${shortHash(tx.hash)} — submitted, not confirmed.`;
    if (tx.status === 'confirmed') {
      const block = tx.blockNumber == null ? null : asBig(tx.blockNumber);
      return ` Confirmed ${shortHash(tx.hash)}${block != null ? ` in block ${block.toString()}` : ''}.`;
    }
    if (tx.status === 'reverted') return ` Reverted on-chain ${shortHash(tx.hash)}.`;
    return ` Unconfirmed ${shortHash(tx.hash)} — no receipt yet.`;
  }

  function renderWallet() {
    const account = state.wallet.account;
    const connectBtn = $('connectBtn');
    if (connectBtn) connectBtn.textContent = account ? 'Reconnect / switch account' : 'Connect wallet';

    const chainName = state.wallet.chainId ? chainLabel(state.wallet.chainId) : null;

    setText(
      'walletStatus',
      account
        ? `${shortAddr(account)}${chainName ? ` · ${chainName}` : ''}`
        : 'No wallet connected.',
    );

    const note = $('ownerNote');
    if (!note) return;
    note.className = 'owner-note';
    if (state.preview) {
      note.textContent = 'Preview mode — owner checks are disabled.';
      return;
    }
    if (!account) {
      note.textContent = '';
      return;
    }
    const snap = state.snapshot;
    if (!snap || !snap.lasna || !snap.lasna.ok || !snap.lasna.owner) {
      note.textContent = 'Owner unavailable until the Reactive contract is configured and readable.';
      return;
    }
    if (account.toLowerCase() === snap.lasna.owner.toLowerCase()) {
      note.classList.add('is-owner');
      note.textContent = `Owner verified: ${shortAddr(snap.lasna.owner)}`;
    } else {
      note.classList.add('is-not-owner');
      note.textContent = `Connected account is not the owner (${shortAddr(snap.lasna.owner)}).`;
    }
  }

  function updateReassert() {
    const button = $('reassertBtn');
    const hint = $('reassertHint');
    if (!button || !hint) return;

    const snap = state.snapshot;
    const account = state.wallet.account;
    button.disabled = true;
    hint.className = 'muted small';
    const setHint = (text) => {
      hint.textContent = `${text}${txHint()}`;
    };

    if (state.preview) {
      button.textContent = 'Reassert state';
      setHint('Preview mode: no transaction can be sent.');
      return;
    }
    if (!snap || !snap.lasna || !snap.lasna.ok) {
      button.textContent = 'Reassert state';
      setHint('Configure the Reactive contract on Lasna first.');
      return;
    }
    if (!account) {
      button.textContent = 'Reassert state';
      setHint('Connect a wallet on Lasna to check owner access.');
      return;
    }
    if (!snap.lasna.owner) {
      button.textContent = 'Reassert state';
      setHint('Owner read unavailable.');
      return;
    }
    if (account.toLowerCase() !== snap.lasna.owner.toLowerCase()) {
      button.textContent = 'Reassert state';
      setHint('Only the Reactive contract owner can reassert.');
      return;
    }

    button.disabled = false;
    button.textContent = `Reassert ${snap.lasna.stale ? 'pause' : 'resume'} (owner)`;
    setHint('Owner verified. This sends one Lasna transaction; it does not prove delivery.');
  }

  function renderTimeline() {
    const list = $('timelineList');
    const empty = $('timelineEmpty');
    const meta = $('timelineMeta');
    const error = $('timelineError');
    if (!list || !empty || !meta || !error) return;

    const filtered = state.events.filter((event) => state.filter === 'all' || event.kind === state.filter);
    const timed = filtered.filter((event) => event.ts != null);
    const untimed = filtered.filter((event) => event.ts == null);

    if (state.preview) {
      meta.textContent = `Simulated preview · ${filtered.length} sample event${filtered.length === 1 ? '' : 's'} · newest first`;
    } else if (!state.snapshot) {
      meta.textContent = 'No data loaded.';
    } else {
      const unknownNote = untimed.length
        ? ` · ${untimed.length} without a block timestamp (listed last)`
        : '';
      meta.textContent = `${filtered.length} event${filtered.length === 1 ? '' : 's'} in the lookback window · newest first${unknownNote}`;
    }

    error.textContent = state.timelineError || '';
    empty.classList.toggle('hidden', filtered.length > 0);
    list.innerHTML = '';

    // Timestamped events are shown newest first. Events whose own chain did not return a
    // block timestamp are kept out of that ordering and listed separately below.
    const ordered = timed.slice().reverse().concat(untimed);
    for (const event of ordered) {
      const li = document.createElement('li');
      const missingTime = event.ts == null;
      li.className = `timeline-item${missingTime ? ' is-untimed' : ''}`;
      li.dataset.kind = event.kind;

      const time = missingTime ? 'unknown' : fmtShortTime(event.ts);
      const fullTime = missingTime ? 'block timestamp unavailable; not used for ordering' : fmtTime(event.ts);
      const chain = CHAINS[event.chainKey] || CHAINS.base;
      const txLink =
        event.txHash && !event.sample
          ? `<a href="${esc(`${chain.explorer}/tx/${event.txHash}`)}" target="_blank" rel="noopener">tx ${shortHash(event.txHash)}</a>`
          : '';
      const blockLabel =
        event.block == null ? '' : `<span class="muted small">block ${esc(event.block.toString())}</span>`;
      const unknownChip = missingTime ? '<span class="chip chip-warn">time unknown</span>' : '';
      const sampleChip = event.sample ? '<span class="chip chip-sample">sample</span>' : '';

      li.innerHTML = `
        <span class="tl-time" title="${esc(fullTime)}">${esc(time)}</span>
        <span class="tl-dot dot dot-${esc(event.tone || 'muted')}"></span>
        <div class="tl-body">
          <div class="tl-title">${esc(event.name)} <span class="chip ${chain.chip}">${esc(chain.short)}</span>${unknownChip}${sampleChip}</div>
          <div class="tl-detail">${esc(event.detail)}</div>
        </div>
        <div class="tl-links">${txLink}${blockLabel}</div>
      `;
      list.appendChild(li);
    }
  }

  // ---------------------------------------------------------------------------
  // Formatting
  // ---------------------------------------------------------------------------

  function fmtDuration(seconds) {
    const s = Math.max(0, Math.round(Number(seconds)));
    if (!Number.isFinite(s)) return '—';
    if (s < 60) return `${s}s`;
    const m = Math.floor(s / 60);
    const rs = s % 60;
    if (m < 60) return `${m}m ${rs}s`;
    const h = Math.floor(m / 60);
    const rm = m % 60;
    if (h < 48) return `${h}h ${rm}m`;
    return `${Math.floor(h / 24)}d ${h % 24}h`;
  }

  function fmtTime(value) {
    if (value == null) return '—';
    const n = Number(value);
    if (!Number.isFinite(n) || n === 0) return '—';
    return new Date(n * 1000).toISOString().replace('T', ' ').replace('.000Z', ' UTC');
  }

  function fmtShortTime(value) {
    if (value == null) return '—';
    const n = Number(value);
    if (!Number.isFinite(n) || n === 0) return '—';
    return new Date(n * 1000).toISOString().slice(11, 19);
  }

  function shortAddr(address) {
    if (!address) return '—';
    return `${address.slice(0, 6)}…${address.slice(-4)}`;
  }

  function shortHash(hash) {
    if (!hash) return '—';
    return `${hash.slice(0, 8)}…${hash.slice(-6)}`;
  }

  // ---------------------------------------------------------------------------
  // Wallet
  // ---------------------------------------------------------------------------

  async function connectWallet() {
    if (!window.ethereum) {
      toast('No injected wallet found. Install a browser wallet to use owner controls.', true);
      return;
    }
    try {
      const accounts = await window.ethereum.request({ method: 'eth_requestAccounts' });
      state.wallet.account = accounts && accounts[0] ? accounts[0].toLowerCase() : null;
      state.wallet.chainId = await window.ethereum.request({ method: 'eth_chainId' });
      renderWallet();
      updateReassert();
    } catch (error) {
      toast(`Wallet connection not completed: ${walletErrorMessage(error)}`, true);
    }
  }

  async function waitForReceipt(url, txHash, { timeoutMs = 120000, intervalMs = 2500 } = {}) {
    const deadline = Date.now() + timeoutMs;
    let lastError = null;
    let sawResponse = false;
    while (Date.now() < deadline) {
      let json;
      try {
        json = await rpcFetch(url, {
          jsonrpc: '2.0',
          id: 1,
          method: 'eth_getTransactionReceipt',
          params: [txHash],
        });
      } catch (error) {
        lastError = error;
        await new Promise((resolve) => setTimeout(resolve, intervalMs));
        continue;
      }
      if (json && json.error) throw new Error(json.error.message || 'receipt lookup failed');
      sawResponse = true;
      if (json && json.result) return json.result;
      await new Promise((resolve) => setTimeout(resolve, intervalMs));
    }
    if (!sawResponse && lastError) throw lastError;
    return null;
  }

  function receiptStatusOf(receipt) {
    if (!receipt || typeof receipt !== 'object') return null;
    return asBig(receipt.status);
  }

  async function ensureChain(chainKey) {
    if (!window.ethereum) throw new Error('No injected wallet found.');
    const chain = CHAINS[chainKey];

    const current = await window.ethereum.request({ method: 'eth_chainId' });
    if (String(current).toLowerCase() === chain.hex.toLowerCase()) {
      state.wallet.chainId = current;
      renderWallet();
      return chain;
    }

    try {
      await window.ethereum.request({
        method: 'wallet_switchEthereumChain',
        params: [{ chainId: chain.hex }],
      });
    } catch (error) {
      const code = error && error.code;
      const message = (error && error.message) || '';
      if (code === 4902 || /unrecognized|not added|unknown chain|try adding/i.test(message)) {
        try {
          await window.ethereum.request({
            method: 'wallet_addEthereumChain',
            params: [
              {
                chainId: chain.hex,
                chainName: chain.name,
                nativeCurrency: chain.currency,
                rpcUrls: [chain.rpc],
                blockExplorerUrls: [chain.explorer],
              },
            ],
          });
        } catch (addError) {
          const addMessage = (addError && addError.message) || '';
          if (!/already|exists|added/i.test(addMessage)) {
            throw new Error(`Could not add ${chain.name}: ${walletErrorMessage(addError)}`);
          }
        }
        // Some wallets add the chain without switching to it, so switch again explicitly.
        await window.ethereum.request({
          method: 'wallet_switchEthereumChain',
          params: [{ chainId: chain.hex }],
        });
      } else {
        throw new Error(walletErrorMessage(error));
      }
    }

    const after = await window.ethereum.request({ method: 'eth_chainId' });
    state.wallet.chainId = after;
    renderWallet();
    if (String(after).toLowerCase() !== chain.hex.toLowerCase()) {
      throw new Error(
        `Wallet is still on ${chainLabel(after)}; switch to ${chain.name} (${chain.id}) and retry.`,
      );
    }
    return chain;
  }

  async function reassert() {
    const snap = state.snapshot;
    if (state.preview) {
      toast('Preview mode cannot send transactions.', true);
      return;
    }
    if (!snap || !snap.lasna || !snap.lasna.ok) {
      toast('Reactive contract is not readable.', true);
      return;
    }
    if (!state.wallet.account) {
      toast('Connect the owner wallet first.', true);
      return;
    }
    if (!snap.lasna.owner || state.wallet.account.toLowerCase() !== snap.lasna.owner.toLowerCase()) {
      toast('Connected account is not the Reactive contract owner.', true);
      return;
    }

    let txHash;
    try {
      await ensureChain('lasna');
      txHash = await window.ethereum.request({
        method: 'eth_sendTransaction',
        params: [
          {
            from: state.wallet.account,
            to: snap.config.reactive,
            data: SELECTORS.reassertState,
          },
        ],
      });
    } catch (error) {
      toast(`Reassert not sent: ${walletErrorMessage(error)}`, true);
      return;
    }

    if (typeof txHash !== 'string' || !txHash) {
      toast(
        'The wallet returned no transaction hash. No confirmation was observed; check the wallet before retrying.',
        true,
      );
      return;
    }

    state.wallet.tx = { hash: txHash, status: 'submitted', blockNumber: null };
    updateReassert();
    toast(
      `Reassert submitted: ${shortHash(txHash)}. Waiting for a receipt; submitted is not confirmed.`,
    );

    let receipt;
    try {
      receipt = await waitForReceipt(state.config.lasnaRpc, txHash);
    } catch (error) {
      state.wallet.tx = { hash: txHash, status: 'unknown', blockNumber: null };
      updateReassert();
      toast(
        `Reassert ${shortHash(txHash)} was submitted, but the receipt lookup failed: ${walletErrorMessage(error)}. Still unconfirmed.`,
        true,
      );
      return;
    }

    if (!receipt) {
      state.wallet.tx = { hash: txHash, status: 'unknown', blockNumber: null };
      updateReassert();
      toast(
        `Reassert ${shortHash(txHash)} was submitted but no receipt arrived within 120s. It is still unconfirmed; check the Lasna explorer.`,
        true,
      );
      return;
    }

    const status = receiptStatusOf(receipt);
    const block = asBig(receipt.blockNumber);
    if (status === 1n) {
      state.wallet.tx = { hash: txHash, status: 'confirmed', blockNumber: receipt.blockNumber };
      toast(
        `Reassert confirmed${block != null ? ` in Lasna block ${block.toString()}` : ''} (${shortHash(txHash)}).`,
      );
    } else if (status === 0n) {
      state.wallet.tx = { hash: txHash, status: 'reverted', blockNumber: receipt.blockNumber };
      toast(`Reassert reverted on Lasna (${shortHash(txHash)}). No state change was confirmed.`, true);
    } else {
      state.wallet.tx = { hash: txHash, status: 'unknown', blockNumber: receipt.blockNumber };
      toast(`Receipt for ${shortHash(txHash)} had no readable status; do not treat it as success.`, true);
    }
    updateReassert();
    renderWallet();
    await refresh({ silent: true });
  }

  // ---------------------------------------------------------------------------
  // Preview
  // ---------------------------------------------------------------------------

  function nowSec() {
    return Math.floor(Date.now() / 1000);
  }

  function sampleEvent(ts, chainKey, kind, name, detail, tone, block) {
    return {
      ts: BigInt(ts),
      chainKey,
      kind,
      name,
      detail,
      tone,
      block: BigInt(block),
      logIndex: 0n,
      txHash: null,
      sample: true,
    };
  }

  function previewSnapshot(now, options) {
    return {
      lasna: {
        ok: true,
        address: '',
        chainId: BigInt(CHAINS.lasna.id),
        warning: null,
        stale: options.stale,
        lastHeartbeatAt: BigInt(now - options.age),
        heartbeatTimeout: 60n,
        lastNonce: BigInt(options.nonce),
        recoveryCount: BigInt(options.recovery),
        callbackSequence: BigInt(options.seq),
        callbackRecipient: '0x1111111111111111111111111111111111111111',
        owner: '0x1111111111111111111111111111111111111111',
        blockNumber: 5000n,
        blockTimestamp: BigInt(now),
      },
      base: {
        ok: true,
        address: '',
        chainId: BigInt(CHAINS.base.id),
        warning: null,
        paused: options.paused,
        lastCallbackSequence: BigInt(options.observed),
        lastTransitionAt: options.transitionAge == null ? 0n : BigInt(now - options.transitionAge),
        actionCount: BigInt(options.actions == null ? 0 : options.actions),
        blockNumber: 9000n,
        blockTimestamp: BigInt(now),
      },
      config: state.config,
      fetchedAt: Date.now(),
    };
  }

  const PREVIEW_SCENARIOS = {
    healthy: {
      label: 'Healthy',
      build(now) {
        return previewSnapshot(now, { stale: false, paused: false, recovery: 0, seq: 0, observed: 0, age: 12, nonce: 7, actions: 12 });
      },
      events(now) {
        return [
          sampleEvent(now - 132, 'base', 'liveness', 'Heartbeat', 'nonce #6', 'ok', 8988),
          sampleEvent(now - 72, 'lasna', 'intent', 'Heartbeat accepted', 'nonce #6', 'ok', 4997),
          sampleEvent(now - 12, 'base', 'liveness', 'Heartbeat', 'nonce #7', 'ok', 9000),
          sampleEvent(now - 10, 'lasna', 'intent', 'Heartbeat accepted', 'nonce #7', 'ok', 5000),
        ];
      },
    },
    requested: {
      label: 'Pause requested (not observed)',
      build(now) {
        return previewSnapshot(now, { stale: true, paused: false, recovery: 0, seq: 1, observed: 0, age: 95, nonce: 6, actions: 12 });
      },
      events(now) {
        return [
          sampleEvent(now - 95, 'base', 'liveness', 'Heartbeat', 'nonce #6', 'ok', 8988),
          sampleEvent(now - 60, 'lasna', 'liveness', 'Silence detected', 'heartbeat aged past the timeout', 'warn', 4997),
          sampleEvent(now - 60, 'lasna', 'intent', 'Pause requested', 'pause requested · seq 1', 'warn', 4997),
        ];
      },
    },
    paused: {
      label: 'Destination paused',
      build(now) {
        return previewSnapshot(now, { stale: true, paused: true, recovery: 0, seq: 1, observed: 1, age: 95, nonce: 6, transitionAge: 58, actions: 0 });
      },
      events(now) {
        return [
          sampleEvent(now - 95, 'base', 'liveness', 'Heartbeat', 'nonce #6', 'ok', 8988),
          sampleEvent(now - 60, 'lasna', 'liveness', 'Silence detected', 'heartbeat aged past the timeout', 'warn', 4997),
          sampleEvent(now - 60, 'lasna', 'intent', 'Pause requested', 'pause requested · seq 1', 'warn', 4997),
          sampleEvent(now - 58, 'base', 'destination', 'Destination paused', 'isPaused() = true · seq 1', 'paused', 8999),
        ];
      },
    },
    recovering: {
      label: 'Recovering (1 of 2)',
      build(now) {
        return previewSnapshot(now, { stale: true, paused: true, recovery: 1, seq: 1, observed: 1, age: 18, nonce: 7, transitionAge: 58, actions: 0 });
      },
      events(now) {
        return [
          sampleEvent(now - 95, 'base', 'liveness', 'Heartbeat', 'nonce #6', 'ok', 8988),
          sampleEvent(now - 60, 'lasna', 'liveness', 'Silence detected', 'heartbeat aged past the timeout', 'warn', 4997),
          sampleEvent(now - 60, 'lasna', 'intent', 'Pause requested', 'pause requested · seq 1', 'warn', 4997),
          sampleEvent(now - 58, 'base', 'destination', 'Destination paused', 'isPaused() = true · seq 1', 'paused', 8999),
          sampleEvent(now - 18, 'base', 'liveness', 'Heartbeat', 'nonce #7', 'ok', 9002),
          sampleEvent(now - 16, 'lasna', 'liveness', 'Recovery heartbeat', 'recovery 1/2 · nonce #7', 'warn', 5001),
        ];
      },
    },
    resumed: {
      label: 'Resumed',
      build(now) {
        return previewSnapshot(now, { stale: false, paused: false, recovery: 0, seq: 2, observed: 2, age: 6, nonce: 8, transitionAge: 4, actions: 1 });
      },
      events(now) {
        return [
          sampleEvent(now - 95, 'base', 'liveness', 'Heartbeat', 'nonce #6', 'ok', 8988),
          sampleEvent(now - 60, 'lasna', 'liveness', 'Silence detected', 'heartbeat aged past the timeout', 'warn', 4997),
          sampleEvent(now - 60, 'lasna', 'intent', 'Pause requested', 'pause requested · seq 1', 'warn', 4997),
          sampleEvent(now - 58, 'base', 'destination', 'Destination paused', 'isPaused() = true · seq 1', 'paused', 8999),
          sampleEvent(now - 18, 'base', 'liveness', 'Heartbeat', 'nonce #7', 'ok', 9002),
          sampleEvent(now - 16, 'lasna', 'liveness', 'Recovery heartbeat', 'recovery 1/2 · nonce #7', 'warn', 5001),
          sampleEvent(now - 8, 'base', 'liveness', 'Heartbeat', 'nonce #8', 'ok', 9004),
          sampleEvent(now - 6, 'lasna', 'liveness', 'Recovery heartbeat', 'recovery 2/2 · nonce #8', 'warn', 5002),
          sampleEvent(now - 6, 'lasna', 'intent', 'Resume requested', 'resume requested · seq 2', 'warn', 5002),
          sampleEvent(now - 4, 'base', 'destination', 'Destination resumed', 'isPaused() = false · seq 2', 'ok', 9005),
        ];
      },
    },
  };

  function renderPreviewButtons() {
    const host = $('previewScenarios');
    if (!host) return;
    host.innerHTML = '';
    for (const [key, scenario] of Object.entries(PREVIEW_SCENARIOS)) {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'btn';
      button.dataset.scenario = key;
      button.textContent = scenario.label;
      button.addEventListener('click', () => enterPreview(key));
      host.appendChild(button);
    }
    highlightPreview();
  }

  function highlightPreview() {
    document.querySelectorAll('#previewScenarios [data-scenario]').forEach((button) => {
      button.classList.toggle('is-on', button.dataset.scenario === state.preview);
    });
  }

  function enterPreview(key) {
    const scenario = PREVIEW_SCENARIOS[key];
    if (!scenario) return;
    state.preview = key;
    const now = nowSec();
    state.snapshot = scenario.build(now);
    state.events = scenario.events(now);
    state.timelineError = null;
    state.lastUpdated = Date.now();
    $('previewBanner').classList.remove('hidden');
    $('previewPanel').classList.remove('hidden');
    $('previewBtn').textContent = 'Exit preview';
    renderAll();
    highlightPreview();
  }

  function exitPreview({ silent = false } = {}) {
    state.preview = null;
    state.snapshot = null;
    state.events = [];
    state.timelineError = null;
    const banner = $('previewBanner');
    const panel = $('previewPanel');
    if (banner) banner.classList.add('hidden');
    if (panel) panel.classList.add('hidden');
    const button = $('previewBtn');
    if (button) button.textContent = 'Preview demo';
    renderAll();
    if (!silent) refresh();
  }

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  function populateSettings() {
    $('lasnaRpc').value = state.config.lasnaRpc;
    $('baseRpc').value = state.config.baseRpc;
    $('reactiveAddress').value = state.config.reactive;
    $('destinationAddress').value = state.config.destination;
    $('emitterAddress').value = state.config.emitter;
    $('lookback').value = String(state.config.lookback);
    $('settingsError').textContent = '';
  }

  function readSettings() {
    const cfg = {
      lasnaRpc: $('lasnaRpc').value.trim(),
      baseRpc: $('baseRpc').value.trim(),
      reactive: $('reactiveAddress').value.trim().toLowerCase(),
      destination: $('destinationAddress').value.trim().toLowerCase(),
      emitter: $('emitterAddress').value.trim().toLowerCase(),
      lookback: clampLookback($('lookback').value),
    };

    if (!/^https?:\/\//i.test(cfg.lasnaRpc)) throw new Error('Lasna RPC must be an http(s) URL.');
    if (!/^https?:\/\//i.test(cfg.baseRpc)) throw new Error('Base RPC must be an http(s) URL.');
    for (const [label, value] of [
      ['Reactive', cfg.reactive],
      ['Destination', cfg.destination],
      ['Emitter', cfg.emitter],
    ]) {
      if (value && !isAddress(value)) throw new Error(`${label} address must be 0x followed by 40 hex characters.`);
    }
    return cfg;
  }

  // ---------------------------------------------------------------------------
  // Init
  // ---------------------------------------------------------------------------

  function bind() {
    $('settingsBtn').addEventListener('click', () => {
      const panel = $('settingsPanel');
      const showing = panel.classList.toggle('hidden') === false;
      $('settingsBtn').setAttribute('aria-expanded', String(showing));
    });
    $('closeSettings').addEventListener('click', () => {
      $('settingsPanel').classList.add('hidden');
      $('settingsBtn').setAttribute('aria-expanded', 'false');
    });

    $('settingsForm').addEventListener('submit', (event) => {
      event.preventDefault();
      try {
        const cfg = readSettings();
        state.config = cfg;
        saveConfig(cfg);
        $('settingsError').textContent = '';
        $('settingsPanel').classList.add('hidden');
        $('settingsBtn').setAttribute('aria-expanded', 'false');
        toast('Settings saved. Reading configured chains…');
        refresh();
      } catch (error) {
        $('settingsError').textContent = error.message || String(error);
      }
    });

    $('clearSettings').addEventListener('click', () => {
      state.config = { ...DEFAULT_CONFIG };
      saveConfig(state.config);
      populateSettings();
      refresh();
    });

    $('refreshBtn').addEventListener('click', () => refresh());
    $('previewBtn').addEventListener('click', () => {
      if (state.preview) exitPreview();
      else enterPreview('healthy');
    });
    $('exitPreviewBtn').addEventListener('click', () => exitPreview());

    $('connectBtn').addEventListener('click', connectWallet);
    $('reassertBtn').addEventListener('click', reassert);

    document.querySelectorAll('[data-filter]').forEach((button) => {
      button.addEventListener('click', () => {
        state.filter = button.dataset.filter;
        document.querySelectorAll('[data-filter]').forEach((b) => b.classList.toggle('is-on', b === button));
        renderTimeline();
      });
    });

    if (window.ethereum) {
      window.ethereum.on('accountsChanged', (accounts) => {
        state.wallet.account = accounts && accounts[0] ? accounts[0].toLowerCase() : null;
        renderWallet();
        updateReassert();
      });
      window.ethereum.on('chainChanged', (chainId) => {
        state.wallet.chainId = chainId;
        renderWallet();
      });
    }
  }

  function init() {
    populateSettings();
    renderPreviewButtons();
    bind();
    renderAll();
    refresh();

    setInterval(() => {
      if (state.preview) return;
      if (document.visibilityState !== 'visible') return;
      if (!isAddress(state.config.reactive) && !isAddress(state.config.destination)) return;
      refresh({ silent: true });
    }, 15000);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
