export const hour = 3_600_000;

// Capability floor and cold-start weekly percentage points per 100k tokens.
// Policy priors, not prices. Only route to these IDs when actually available.
const catalog = [
  ["opendesign/deepseek-v4.1-flash-eco", 1, .04],
  ["opencode-go/deepseek-v4.1-flash", 1, .05],
  ["opendesign/deepseek-v4-pro", 2, .10],
  ["opencode-go/kimi-k3.1-pro-fast", 2, .12],
  ["commandcode/claude-sonnet-5-5", 3, .20],
  ["claude-agent/sonnet", 3, .25],
  ["commandcode/claude-opus-5-5", 4, .42],
  ["openai/gpt-6.3-astra", 4, .45],
  ["claude-agent/opus", 4, .50],
].map(([id, tier, rate]) => ({ id, tier, rate, provider: id.split("/")[0] }));

const tasks = {
  scout: [1, 25_000], implement: [2, 100_000], debug: [3, 150_000],
  review: [3, 70_000], vision: [3, 80_000], expert: [4, 180_000],
};

export function classify({ agent, description = "" }) {
  const tag = /^\[(scout|implement|debug|review|vision|expert)\]/i.exec(description)?.[1];
  if (tag) return tag.toLowerCase();
  if (/gui|screenshot|截图|视觉/i.test(description)) return "vision";
  if (/architect|security|migration|架构|安全|迁移/i.test(description)) return "expert";
  if (/review|audit|审查|评审/i.test(description)) return "review";
  if (/debug|diagnos|排查|调试/i.test(description)) return "debug";
  return agent === "explore" ? "scout" : "implement";
}

export function windows(reading, id = "") {
  if (reading?.status !== "ready" || reading.cached) return [];
  if (reading.subscriptionUsed === null) return [];
  return (reading.windows ?? []).filter(({ label }) => {
    const [, scope] = label.split(" · ");
    return !id || !scope || id.toLowerCase().includes(scope.toLowerCase());
  }).map(w => w.label === "monthly" && reading.subscriptionUsed != null
    ? { ...w, usedPercent: reading.subscriptionUsed } : w);
}

const duration = label => ({ weekly: 168, monthly: 720, rolling: 5 }[label] ||
  (label.endsWith("h") && parseFloat(label)) || 168);

export function budget({ label, resetsAt, usedPercent }, { held, burn }, now) {
  const hours = duration(label.split(" · ")[0]);
  const left = resetsAt == null ? hours : (resetsAt - now) / hour;
  const keep = 15 * Math.min(1, left / 24, hours / 24);
  const available = 100 - usedPercent - held - keep;
  const pace = left > 0 && usedPercent >= 0 ? Math.max(0, available / left) : 0;
  const pressure = Math.max(.5, Math.min(4, (burn ?? pace) / pace));
  return { hours, available, pace, pressure };
}

// Fit delta = sum(tokens / 100k * rate) by non-negative coordinate descent.
// Skip unidentifiable mixes; require independent observations per model.
export function calibrate(rows) {
  const rates = new Map();
  for (const { usage } of rows) for (const id of usage.keys()) rates.set(id, 0);
  const anchors = new Map();
  for (const { usage, delta } of rows) {
    if (usage.size !== 1) continue;
    const [[id, units]] = usage;
    if (!anchors.has(id)) anchors.set(id, []);
    anchors.get(id).push(delta / units);
  }
  for (const id of rates.keys()) {
    const values = anchors.get(id) ?? [];
    if (values.length < 3) rates.delete(id);
    else rates.set(id, values.sort((a, b) => a - b)[Math.floor(values.length / 2)]);
  }
  const usable = rows.filter(({ usage, delta }) => {
    let predicted = 0;
    for (const [id, units] of usage) predicted += units * rates.get(id);
    return predicted >= delta / 3 && predicted <= delta * 3;
  });
  for (let pass = 0; pass < 6; pass++) for (const id of rates.keys()) {
    let xy = 0, xx = 0;
    for (const { usage, delta } of usable) {
      const x = usage.get(id);
      if (!x) continue;
      let y = delta;
      for (const [other, units] of usage) if (other !== id) y -= units * rates.get(other);
      xy += x * y;
      xx += x * x;
    }
    if (xx) rates.set(id, Math.max(0, xy / xx));
  }
  return rates;
}

function quality(tier, outcomes, explore) {
  // Beta prior with ten pseudo-observations. Integer shapes let us sample
  // Gamma(n,1) as a sum of independent exponential variables.
  const pass = 5 + tier;
  const a = pass + outcomes.filter(x => x === 1).length;
  const b = 10 - pass + outcomes.filter(x => x === 0).length;
  if (!explore) return a / (a + b);
  const gamma = n => {
    let sum = 0;
    while (n--) sum -= Math.log(1 - Math.random());
    return sum;
  };
  const x = gamma(a);
  return x / (x + gamma(b));
}

export function choose({ kind, models, readings, history, now, commander, upgrade }) {
  const [floor, typical] = tasks[kind];
  const previous = catalog.find(m => m.id === upgrade);
  const choices = [];
  for (const { id, tier, rate, provider } of catalog) {
    if (tier < floor || id === upgrade || (previous && tier < Math.min(4, previous.tier + 1))) continue;
    const model = models.find(m => `${m.providerID}/${m.id}` === id);
    if (!model?.enabled || !model.capabilities.tools || model.status === "deprecated") continue;
    if (kind === "vision" && !model.capabilities.input.includes("image")) continue;
    const limits = windows(readings[provider], id);
    if (!limits.some(w => w.label === "weekly")) continue;
    if (["commandcode", "opencode-go"].includes(provider) && !limits.some(w => w.label === "monthly")) continue;
    const { sizes, outcomes } = history.tasks(kind, id);
    const learned = sizes.length >= 5;
    const median = learned ? sizes[Math.floor(sizes.length / 2)] : typical;
    const p90 = learned ? sizes[Math.ceil(.9 * sizes.length) - 1] : typical * 2;
    const reserve = {};
    let score = 0;
    for (const limit of limits) {
      const { label } = limit;
      const stats = history.window(provider, label);
      const { hours, available, pace, pressure } = budget(limit, stats, now);
      const price = stats.rates.get(id) || rate * 168 / hours;
      reserve[label] = p90 * price / 100_000;
      if (!(pace > 0 && available >= reserve[label])) {
        score = Infinity;
        break;
      }
      // Compare windows in hours of sustainable spend, not raw percentages.
      score = Math.max(score, median * price / 100_000 / pace * pressure);
    }
    if (!Number.isFinite(score)) continue;
    const explore = kind === "scout" && !upgrade && outcomes.length >= 10;
    const success = quality(tier, outcomes, explore);
    if (provider === commander) score *= 2;
    score += (1 - success) * [0, .1, .5, 3, 4][floor]; // expected review/rework hours
    const variant = floor >= 3 && model.variants?.some(v => v.id === "high") ? "#high" : "";
    choices.push({ id, variant, reserve, score, success, samples: sizes.length });
  }
  return choices.sort((a, b) => a.score - b.score)[0];
}
