// Walks every order of six moves through the real sign-in script, in memory.
// Run from the app's folder: node spec/javascript/login_controller_walk.js
// A Mac without Node has a script runtime built in. It always exits 0, so look for the last line, "proved":
// /System/Library/Frameworks/JavaScriptCore.framework/Helpers/jsc spec/javascript/login_controller_walk.js
const inNode = typeof process !== "undefined";
const SOURCE = inNode ? require("node:fs").readFileSync("src/javascript/login_controller.js", "utf8") : readFile("src/javascript/login_controller.js");
const say = inNode ? console.log : print;
const MOVES_IN_AN_ORDER = 6;

// Where each move leads. A move that is not listed changes nothing.
const LEADS_TO = {
  idle: { submit: "pending" },
  pending: { destination: "succeeded", 403: "refused", 500: "failed", dropped: "failed", unreadable: "failed", nowhere: "failed" },
  refused: { submit: "pending" },
  failed: { submit: "pending" },
  succeeded: { back: "idle" },
};
const ANSWERS = Object.keys(LEADS_TO.pending);

const RULES = {
  "each attempt sends one request, and only one is under way": (page, fact) =>
    page.sent === fact.attempts && page.waiting.length === (fact.state === "pending" ? 1 : 0),
  "the button is on when the fields are right and nobody is being signed in": (page, fact) =>
    page.form.submitButtonTarget.disabled === (!fact.filled || ["pending", "succeeded"].includes(fact.state)),
  "an expired form says so until the next attempt": (page, fact) => page.form.refusedTarget.hidden === (fact.state !== "refused"),
  "a failed attempt says so until the next attempt": (page, fact) => page.form.failedTarget.hidden === (fact.state !== "failed"),
  "each destination is visited once, and nothing else moves the visitor": (page, fact) => page.visited.length === fact.successes,
};

// Each broken version of the script, and the rule that must notice it.
const [ONE_REQUEST, BUTTON, EXPIRED, FAILED, DESTINATION] = Object.keys(RULES);
const BROKEN = [
  [ONE_REQUEST, "if (this.isSigningIn()) return;", ""],
  [BUTTON, "this.isSigningIn() || ", ""],
  [BUTTON, 'if (event.persisted && this.attempt === "succeeded")', "if (false)"],
  [EXPIRED, "response.status === 403", "response.status === 499"],
  [EXPIRED, 'attempt !== "refused"', 'this.attempt !== "refused" && this.refusedTarget.hidden'],
  [FAILED, "if (!response.ok) throw", "if (!response.ok) return; if (false) throw"],
  [FAILED, 'this.show("failed");', ""],
  [DESTINATION, "window.location.href = data.redirect_url;", ""],
  [DESTINATION, "if (!data.redirect_url) throw", "if (false) throw"],
];

function openPage(source) {
  const page = { waiting: [], sent: 0, visited: [] };
  const browser = {
    Controller: class {},
    FormData: class { get() { return "token"; } },
    AbortSignal: { timeout: () => null },
    console: { error() {} },
    window: { location: { set href(address) { page.visited.push(address); } } },
    fetch: () => new Promise((answer, drop) => { page.sent++; page.waiting.push({ answer, drop }); }),
  };
  const script = source.replace(/^import .*$/m, "").replace("export default class", "return class");
  page.form = new (new Function(...Object.keys(browser), script)(...Object.values(browser)))();
  Object.assign(page.form, { emailTarget: { validity: { valid: false } }, passwordTarget: { value: "" }, submitButtonTarget: {}, refusedTarget: { hidden: true }, failedTarget: { hidden: true } });
  page.form.connect();
  return page;
}

async function make(move, page, filled) {
  const submit = () => page.form.handleSubmit({ preventDefault() {} });
  if (move === "click" && !page.form.submitButtonTarget.disabled) submit();
  if (move === "enter" && filled) submit();
  if (move === "type") {
    page.form.emailTarget.validity.valid = filled;
    page.form.passwordTarget.value = filled ? "secret" : "";
    page.form.handleInput();
  }
  if (move === "back") page.form.handleReturn({ persisted: true });
  if (ANSWERS.includes(move)) {
    const request = page.waiting.shift();
    const json = { destination: async () => ({ redirect_url: "/dashboard" }), nowhere: async () => ({}), unreadable: async () => { throw new Error("not JSON"); } }[move];
    if (move === "dropped") request?.drop(new Error("connection dropped"));
    else request?.answer({ status: Number(move) || 200, ok: !Number(move), json });
  }
  for (let turn = 0; turn < 6; turn++) await null;
}

async function walk(source) {
  const result = { orders: 0, checks: 0, states: new Set(), brokenRules: new Map() };
  async function follow(order, facts) {
    const fact = facts[facts.length - 1];
    result.states.add(fact.state);
    if (order.length === MOVES_IN_AN_ORDER) {
      result.orders++;
      const page = openPage(source);
      for (let i = 0; i <= order.length; i++) {
        if (i > 0) await make(order[i - 1], page, facts[i].filled);
        for (const [rule, holds] of Object.entries(RULES)) {
          result.checks++;
          if (!holds(page, facts[i]) && !result.brokenRules.has(rule)) result.brokenRules.set(rule, order.slice(0, i).join(", "));
        }
      }
      return;
    }
    for (const move of ["click", "enter", "type", "back", ...(fact.state === "pending" ? ANSWERS : [])]) {
      const isSubmit = (move === "click" || move === "enter") && fact.filled;
      const state = LEADS_TO[fact.state][isSubmit ? "submit" : move] ?? fact.state;
      await follow([...order, move], [...facts, {
        state,
        filled: move === "type" ? !fact.filled : fact.filled,
        attempts: fact.attempts + (isSubmit && state !== fact.state ? 1 : 0),
        successes: fact.successes + (state === "succeeded" && state !== fact.state ? 1 : 0),
      }]);
    }
  }
  await follow([], [{ state: "idle", filled: false, attempts: 0, successes: 0 }]);
  return result;
}

async function prove() {
  const intact = async () => {
    const { orders, checks, states, brokenRules } = await walk(SOURCE);
    say(`intact: ${orders} orders, ${checks} checks, states ${[...states].join(", ")}`);
    for (const [rule, order] of brokenRules) throw new Error(`Rule failed: ${rule}. Order: ${order}`);
    if (states.size !== Object.keys(LEADS_TO).length) throw new Error("The walk missed a state");
  };
  await intact();
  for (const [rule, from, to] of BROKEN) {
    if (!SOURCE.includes(from)) throw new Error(`The script no longer contains: ${from}`);
    const { brokenRules } = await walk(SOURCE.replace(from, to));
    if (!brokenRules.has(rule)) throw new Error(`Nobody noticed "${from}" becoming "${to}"`);
    say(`broken "${from}": noticed by "${rule}" after ${brokenRules.get(rule)}`);
  }
  await intact();
  say(`proved: ${Object.keys(RULES).length} rules, ${BROKEN.length} broken versions noticed`);
}

prove().catch((error) => {
  say(String(error));
  inNode ? process.exit(1) : quit(1);
});
