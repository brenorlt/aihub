import React, { useState, useEffect, useRef } from "react";
import { createRoot } from "react-dom/client";
import { Button } from "@heroui/react";
import {
  ChartNoAxesColumn,
  Search,
  Menu,
  ChevronRight,
  ChevronDown,
  Clock3,
  CheckCheck,
  Check,
  FileText,
  ArrowRight,
  ArrowUpRight,
  Box,
  Wallet,
  ShoppingBag,
  FlaskConical,
  CalendarDays,
  Zap,
  X,
  CircleCheck,
  CircleX,
  CircleDashed,
  Copy,
  Bell,
  SlidersHorizontal,
  RefreshCw,
  TriangleAlert,
  Pin,
  Split,
  Trash2,
  Pencil,
  ArrowLeft,
  CalendarClock,
  Eye,
} from "lucide-react";
import claude from "@lobehub/icons-static-svg/icons/claude-color.svg";
import codex from "@lobehub/icons-static-svg/icons/codex-color.svg";
import "./style.css";
import Themes from "./Themes";
import "./themes.css";
import { projects, agents, records as R, day } from "./data";
import { Mark } from "./Art";
const pages = ["Hoje", "Decisões", "Projetos", "Relatórios"],
  projectIcons = [Wallet, Box, ShoppingBag];
const fresh = {
  off: [],
  hidden: [],
  excluded: [],
  done: [],
  snooze: {},
  pin: [],
  split: false,
  goals: {},
  seen: false,
  read: false,
};
const get = () => {
  try {
    return JSON.parse(localStorage.orbitDemo) || fresh;
  } catch {
    return fresh;
  }
};
const choice = (arr, n) =>
  arr.includes(n) ? arr.filter((x) => x !== n) : [...arr, n];
const norm = (t) =>
  t
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase();
const count = (n, s, p) => n + " " + (n === 1 ? s : p);
const ago = (r) => (r.old ? "Ontem" : r.age ? "há " + r.age + " min" : r.t);
function Logo({ a }) {
  return <img className="logo" src={a ? codex : claude} alt={agents[a]} />;
}
function Tile({ p }) {
  let I = projectIcons[p];
  return (
    <span className={"tile p" + p}>
      <I size={18} />
    </span>
  );
}
function Btn({ children, on, primary = false, ...props }) {
  return (
    <Button
      className={"btn " + (primary ? "primary" : "")}
      onPress={on}
      {...props}
    >
      {children}
    </Button>
  );
}
function Status({ r }) {
  const I =
    r.kind === "good" ? CircleCheck : r.kind === "bad" ? CircleX : CircleDashed;
  return (
    <span className={"tag " + r.kind}>
      <I size={14} />
      {r.status}
    </span>
  );
}
function Modal({ close, children, wide }) {
  const dia = useRef();
  useEffect(() => {
    let d = dia.current;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog
      className={wide ? "center" : ""}
      ref={dia}
      onCancel={(e) => {
        e.preventDefault();
        close();
      }}
      onClick={(e) => {
        if (e.target === dia.current) close();
      }}
    >
      <div className="inside">{children}</div>
    </dialog>
  );
}
function App() {
  const [lookup, setLookup] = useState(""),
    [scope, setScope] = useState(-1),
    [bar, setBar] = useState(null),
    [s, set] = useState(get),
    [page, setPage] = useState(0),
    [project, setProject] = useState(-1),
    [mobile, setMobile] = useState(false),
    [stack, setStack] = useState([]),
    [toast, notify] = useState(null),
    [tab, setTab] = useState(0),
    [period, setPeriod] = useState(0),
    [query, search] = useState(""),
    [filter, filterBy] = useState(-1),
    [agent, selectAgent] = useState(-1),
    [date, setDate] = useState(day),
    [rp, setRp] = useState(-1),
    [now, tick] = useState(Date.now()),
    [time, setTime] = useState(""),
    [demo, setup] = useState({ off: [], hidden: [] });
  const timer = useRef(),
    modal = stack.at(-1) || {},
    { type, id } = modal,
    item = R[id];
  useEffect(() => {
    try {
      localStorage.orbitDemo = JSON.stringify(s);
    } catch {}
  }, [s]);
  useEffect(() => {
    let t = setInterval(() => tick(Date.now()), 15000);
    return () => clearInterval(t);
  }, []);
  function msg(text, undo) {
    clearTimeout(timer.current);
    notify({ text, undo });
    timer.current = setTimeout(() => notify(null), 4500);
  }
  function patch(obj, text) {
    set({ ...s, ...obj });
    if (text) msg(text, s);
  }
  function open(type, id) {
    notify(null);
    setStack((v) => [...v, { type, id }]);
    setMobile(false);
    setTime("");
  }
  function close() {
    setStack((v) => v.slice(0, -1));
  }
  function end() {
    setStack([]);
  }
  function go(n, p = -1) {
    setPage(n);
    setProject(p);
    end();
    setMobile(false);
    setTab(0);
    search("");
    filterBy(-1);
    selectAgent(-1);
    if (n === 3) {
      setRp(p);
      setDate(day);
    }
    window.scrollTo(0, 0);
  }
  function find() {
    setLookup("");
    setScope(-1);
    open("search");
  }
  useEffect(() => {
    function keys(e) {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        find();
      }
      if (e.key === "Escape") setMobile(false);
    }
    document.addEventListener("keydown", keys);
    return () => document.removeEventListener("keydown", keys);
  }, []);
  const available = R.filter(
      (r) => !s.hidden.includes(r.p) && !(s.excluded || []).includes(r.a),
    ),
    live = available.filter((r) => !s.off.includes(r.a)),
    group =
      !s.split &&
      !s.off.length &&
      s.done.includes(0) === s.done.includes(3) &&
      ((s.snooze[0] || 0) === (s.snooze[3] || 0) ||
        ((s.snooze[0] || 0) <= now && (s.snooze[3] || 0) <= now));
  const goal = (r) => s.goals[r.i] || r.goal;
  const links = (r) => (group && r.i === 0 ? [r, R[3]] : [r]);
  const title = (r) =>
    r.i === 3 ? "Confirmar frete nos testes de reembolso" : r.title;
  const sort = (r) => (s.done.includes(r.i) ? 2 : s.snooze[r.i] > now ? 1 : 0);
  const ds = live
    .filter((r) => r.age && (!group || r.i !== 3))
    .sort(
      (a, b) =>
        Number(s.pin.includes(b.i)) - Number(s.pin.includes(a.i)) ||
        links(b).length - links(a).length ||
        b.age - a.age,
    );
  const queue = ds.filter((r) => !sort(r)),
    top = queue[0],
    len = queue.length;
  const changes = available
    .filter((r) => period === 2 || (!r.old && (period === 1 || !s.seen)))
    .sort((a, b) => b.date.localeCompare(a.date) || b.t.localeCompare(a.t));
  const results = changes.filter((r) => r.kind),
    verify = results.filter((r) => r.kind !== "good").length;
  const log = changes;
  function desc(r) {
    return links(r).length === 2
      ? "Claude Code e Codex aguardam sua resposta para continuar."
      : r.i === 0
        ? "Claude Code aguarda a regra para concluir o cálculo."
        : r.desc;
  }
  function resolve(r, obj, text) {
    patch(obj, text);
    end();
  }
  function snooze(until) {
    let snooze = { ...s.snooze };
    links(item).forEach((r) => (snooze[r.i] = until));
    resolve(item, { snooze }, until ? "Decisão adiada" : "Decisão reativada");
  }
  function treat(r) {
    let ids = links(r).map((t) => t.i);
    resolve(
      r,
      {
        done:
          sort(r) === 2
            ? s.done.filter((i) => !ids.includes(i))
            : [...s.done, ...ids],
      },
      sort(r) === 2
        ? "Decisão reaberta"
        : "Tratada no hub. Retomada ainda não confirmada.",
    );
  }
  async function copy(txt) {
    try {
      await navigator.clipboard.writeText(txt);
      msg("Copiado para a área de transferência");
    } catch {
      window.prompt("Copie o texto abaixo", txt);
    }
  }
  const visibleProjects = projects
    .map((p, i) => i)
    .filter((i) => !s.hidden.includes(i));
  const options = (
    <>
      <option value={-1}>Todos os projetos</option>
      {visibleProjects.map((i) => (
        <option key={i} value={i}>
          {projects[i]}
        </option>
      ))}
    </>
  );
  function rows(arr, empty = "Nenhuma atividade neste período.") {
    return arr.length ? (
      arr.map((r) => (
        <button
          className="row"
          key={r.i}
          onClick={() => open(r.kind ? "evidence" : "decision", r.i)}
        >
          <Tile p={r.p} />
          <span className="grow">
            <strong>{title(r)}</strong>
            <small>
              {projects[r.p]} <b>·</b>{" "}
              {links(r).length === 2 ? "2 agentes" : agents[r.a]}{" "}
              {s.pin.includes(r.i) && <Pin size={13} />}
            </small>
          </span>
          {r.kind ? (
            <Status r={r} />
          ) : (
            <span className="meta">
              {sort(r) === 2
                ? "Tratada"
                : sort(r) === 1
                  ? new Date(s.snooze[r.i]).toLocaleString("pt-BR", {
                      day: "2-digit",
                      month: "2-digit",
                      hour: "2-digit",
                      minute: "2-digit",
                    })
                  : ago(r)}
            </span>
          )}
          <ChevronRight className="chev" />
        </button>
      ))
    ) : (
      <div className="empty">
        <CircleCheck />
        {empty}
      </div>
    );
  }
  function section(label, children, action, more = "Ver todas") {
    return (
      <section className="panelCard">
        <div className="bar">
          <h2>{label}</h2>
          {action && (
            <button className="link" onClick={action}>
              {more}
              <ArrowRight size={15} />
            </button>
          )}
        </div>
        {children}
      </section>
    );
  }
  function timeline(arr) {
    return (
      <div className="timeline">
        {arr.map((r) => (
          <button
            key={r.i}
            onClick={() => open("session", r.i)}
            className="event"
          >
            <span className="agent">
              <Logo a={r.a} />
            </span>
            <span className="grow">
              <strong>{agents[r.a]}</strong>
              <span className="pair">{r.log}</span>
              <small>{projects[r.p]}</small>
            </span>
            <small>{r.old ? "Ontem" : r.t}</small>
          </button>
        ))}
      </div>
    );
  }
  const periodNames = [
    s.seen ? "Desde 14:32" : "Desde ontem, 18:10",
    "Hoje",
    "Últimos 7 dias",
  ];
  function dashboard() {
    return (
      <>
        {top ? (
          <div className="hero">
            <div className="heroText">
              <div className="priority">
                <span>Decisão prioritária</span>
                {projects[top.p]}
                <b>·</b>
                {ago(top)}
              </div>
              <h1>
                {[
                  ["O reembolso parcial ", "inclui o frete?"],
                  ["Quem pode ", "exportar relatórios?"],
                  ["Qual texto usar ", "no botão de compra?"],
                  ["Qual valor usar ", "no teste de reembolso?"],
                ][top.i].map((part, i) =>
                  i ? <span key={i}>{part}</span> : part,
                )}
              </h1>
              <p>
                {links(top).length === 2
                  ? "Claude Code e Codex precisam dessa regra para concluir o cálculo e os testes."
                  : desc(top)}
              </p>
              <div className="actions">
                <Btn primary on={() => open("decision", top.i)}>
                  Ver decisão
                  <ArrowRight />
                </Btn>
                <Btn on={() => open("snooze", top.i)}>
                  <Clock3 />
                  Adiar
                </Btn>
              </div>
            </div>
          </div>
        ) : (
          <div className="hero">
            <div className="heroText">
              <h1>
                {s.off.length
                  ? "Nenhuma decisão confirmada"
                  : "Tudo em dia por aqui"}
              </h1>
              <p>
                {s.off.length
                  ? "Confira a cobertura das fontes."
                  : "Não há decisões abertas nas fontes conectadas."}
              </p>
              <Btn on={() => go(1)}>
                Revisar fila
                <ArrowRight />
              </Btn>
            </div>
          </div>
        )}
        <div className="heading summary">
          <div>
            <h2>{period === 2 ? "Resumo da semana" : "Resumo do dia"}</h2>
            <p>
              {len ? (
                <>
                  <strong>
                    {count(len, "decisão pendente", "decisões pendentes")}
                  </strong>
                </>
              ) : (
                "Nenhuma decisão pendente"
              )}
              {verify ? (
                <>
                  {" "}
                  e <strong>{count(verify, "entrega", "entregas")}</strong> para
                  verificar.
                </>
              ) : (
                "."
              )}
            </p>
          </div>
          <div className="actions">
            <label className="btn dateSelect">
              <CalendarDays />
              {periodNames[period]}
              <ChevronDown />
              <select
                aria-label="Período"
                value={period}
                onChange={(e) => setPeriod(+e.target.value)}
              >
                {periodNames.map((n, i) => (
                  <option key={n} value={i}>
                    {n}
                  </option>
                ))}
              </select>
            </label>
            <Btn on={() => go(3)}>
              <FileText />
              Relatório
            </Btn>
          </div>
        </div>
        <div className="columns">
          <div className="leftCol">
            {section(
              "Outras decisões",
              rows(queue.slice(1), "Nenhuma outra decisão na fila."),
              () => go(1),
            )}
            {section("Entregas recentes", rows(results.slice(0, 4)), () => {
              go(2);
              setTab(1);
            })}
            <button
              className="link muted"
              disabled={s.seen && !period}
              onClick={() => {
                setPeriod(0);
                patch({ seen: true }, "Período marcado como visto");
              }}
            >
              <CheckCheck size={16} />
              {s.seen && !period
                ? "Período visto às 14:32"
                : "Marcar período como visto"}
            </button>
          </div>
          {section(
            "Atividade dos agentes",
            <>
              {log.length ? (
                <>
                  <div
                    className="chart"
                    aria-label="Intensidade de atividade nas últimas horas"
                    onMouseLeave={() => setBar(null)}
                  >
                    {bar && <span className="chartTip">{bar}</span>}
                    {Array.from({ length: 34 }, (_, i) => {
                      let h = [
                        8, 13, 26, 15, 34, 20, 12, 8, 18, 32, 44, 25, 38, 18,
                        10, 6, 14, 21, 13, 31, 48, 35, 24, 29, 16, 14, 28, 45,
                        58, 38, 26, 34, 53, 38, 24, 12,
                      ][i];
                      const n = Math.max(
                        1,
                        Math.round(
                          (h * visibleProjects.length * (2 - s.off.length)) /
                            18,
                        ),
                      );
                      let info =
                        String(9 + Math.floor(i / 6)).padStart(2, "0") +
                        ":" +
                        String((i % 6) * 10).padStart(2, "0") +
                        " · " +
                        count(n, "evento", "eventos");
                      return (
                        <i
                          key={i}
                          onMouseEnter={() => setBar(info)}
                          style={{ height: n * 3 + "px" }}
                        />
                      );
                    })}
                  </div>
                  <div className="axis">
                    <span>09h</span>
                    <span>10h</span>
                    <span>11h</span>
                    <span>12h</span>
                    <span>13h</span>
                    <span>14h</span>
                  </div>
                  {timeline(log.slice(0, 4))}
                </>
              ) : (
                <div className="empty">Nenhuma atividade nova.</div>
              )}
            </>,
            () => open("activity"),
            "Histórico",
          )}
        </div>
      </>
    );
  }
  function tabs(names) {
    return (
      <div className="tabRow">
        {names.map((n, i) => (
          <button
            key={i}
            className={tab === i ? "chosen" : ""}
            onClick={() => setTab(i)}
          >
            {n}
          </button>
        ))}
      </div>
    );
  }
  function filters() {
    return (
      <div className="actions filters">
        <input
          placeholder="Buscar conversa, arquivo ou objetivo"
          value={query}
          onChange={(e) => search(e.target.value)}
        />
        {project < 0 && (
          <select
            aria-label="Projeto"
            value={filter}
            onChange={(e) => filterBy(+e.target.value)}
          >
            {options}
          </select>
        )}
        <select
          aria-label="Agente"
          value={agent}
          onChange={(e) => selectAgent(+e.target.value)}
        >
          <option value={-1}>Todos os agentes</option>
          {agents.map((a, i) => (
            <option key={a} value={i}>
              {a}
            </option>
          ))}
        </select>
      </div>
    );
  }
  function matches(r, term = query) {
    return norm(
      [
        r.title,
        goal(r),
        r.file,
        r.id,
        r.quote,
        r.task,
        r.log,
        r.detail,
        projects[r.p],
        agents[r.a],
      ].join(" "),
    ).includes(norm(term));
  }
  const listed = available.filter(
    (r) =>
      (project < 0 || project === r.p) &&
      (filter < 0 || filter === r.p) &&
      (agent < 0 || agent === r.a) &&
      matches(r),
  );
  function projectsPage() {
    return (
      <>
        {project >= 0 && (
          <button className="link" onClick={() => go(2)}>
            <ArrowLeft />
            Projetos
          </button>
        )}
        <div className="heading">
          <h1>{project < 0 ? "Projetos" : projects[project]}</h1>
          <Btn on={() => open("sources")}>
            <SlidersHorizontal />
            Gerenciar fontes
          </Btn>
        </div>
        {project < 0 && (
          <div className="gridP">
            {visibleProjects.map((i) => (
              <button className="panelCard" key={i} onClick={() => go(2, i)}>
                <Tile p={i} />
                <h2>{projects[i]}</h2>
                <small>
                  {count(
                    available.filter((r) => r.p === i).length,
                    "sessão",
                    "sessões",
                  )}{" "}
                  ·{" "}
                  {count(
                    queue.filter((r) => r.p === i).length,
                    "decisão",
                    "decisões",
                  )}
                </small>
              </button>
            ))}
          </div>
        )}
        {tabs(["Objetivos", "Entregas", "Conversas", "Linha do tempo"])}
        {filters()}
        {!listed.length ? (
          <div className="empty">Nenhum resultado para esses filtros.</div>
        ) : tab === 0 ? (
          [...new Set(listed.map((r) => r.p + "|" + goal(r)))].map((key) => (
            <div key={key}>
              {section(
                key.substring(key.indexOf("|") + 1),
                sessions(listed.filter((r) => r.p + "|" + goal(r) === key)),
              )}
            </div>
          ))
        ) : tab === 1 ? (
          section("Entregas", rows(listed.filter((r) => r.kind)))
        ) : tab === 2 ? (
          section("Conversas", sessions(listed))
        ) : (
          section(
            "Histórico",
            timeline(
              [...listed].sort(
                (a, b) =>
                  b.date.localeCompare(a.date) || b.t.localeCompare(a.t),
              ),
            ),
          )
        )}
      </>
    );
  }
  function sessions(arr) {
    return arr.length ? (
      arr.map((r) => (
        <button className="row" key={r.i} onClick={() => open("session", r.i)}>
          <Logo a={r.a} />
          <span className="grow">
            <strong>{r.task}</strong>
            <small>
              {projects[r.p]} · {agents[r.a]} · {r.id}
            </small>
          </span>
          <small>{r.old ? "Ontem" : r.t}</small>
          <ChevronRight />
        </button>
      ))
    ) : (
      <div className="empty">Nenhuma conversa encontrada.</div>
    );
  }
  const data = available.filter(
      (r) => r.date === date && (rp < 0 || r.p === rp),
    ),
    pending = ds.filter((r) => data.includes(r) && sort(r) !== 2),
    deliveries = data.filter((r) => r.kind);
  const coverage = [...new Set([...s.off, ...(date < day ? [1] : [])])];
  const passed = deliveries.filter((r) => r.kind === "good").length;
  const failed = deliveries.filter((r) => r.kind === "bad").length;
  const unverified = deliveries.length - passed - failed;
  const digest =
    [
      passed &&
        count(
          passed,
          "entrega com testes aprovados",
          "entregas com testes aprovados",
        ),
      failed && count(failed, "com falha", "com falhas"),
      unverified &&
        count(unverified, "sem verificação atual", "sem verificação atual"),
    ]
      .filter(Boolean)
      .join(" · ") || "Nenhuma entrega registrada";
  const report = [
    "# Resumo de " +
      (rp < 0 ? "todos os projetos" : projects[rp]) +
      " · " +
      date.split("-").reverse().join("/"),
    digest,
    "## Entregas",
    ...deliveries.map(
      (r) => "- " + projects[r.p] + " · " + r.title + " — " + r.status,
    ),
    "## Decisões em aberto",
    ...(!pending.length ? ["Nenhuma decisão em aberto."] : []),
    ...pending.map(
      (r) =>
        "- " +
        projects[r.p] +
        " · " +
        title(r) +
        " — " +
        count(links(r).length, "tarefa", "tarefas"),
    ),
    "## Próximos passos",
    ...[...pending, ...deliveries].map(
      (r) => "- " + projects[r.p] + " · " + r.next,
    ),
    "## Cobertura",
    coverage.length
      ? "Dados parciais de " + coverage.map((i) => agents[i]).join(" e ") + "."
      : "Ambas as fontes atualizadas.",
  ].join("\n");
  function reports() {
    return (
      <>
        <div className="heading">
          <div>
            <h1>Relatórios</h1>
            <p>Revise o dia e confira a origem de cada resultado.</p>
          </div>
          <Btn primary on={() => open("preview")} isDisabled={!data.length}>
            <Eye />
            Revisar e copiar
          </Btn>
        </div>
        <div className="actions filters">
          <select
            aria-label="Data"
            value={date}
            onChange={(e) => setDate(e.target.value)}
          >
            <option value={day}>Hoje, 17 dez 2026</option>
            <option value="2026-12-16">Ontem, 16 dez 2026</option>
          </select>
          <select
            aria-label="Projeto"
            value={rp}
            onChange={(e) => setRp(+e.target.value)}
          >
            {options}
          </select>
        </div>
        {coverage.length > 0 && (
          <div className="notice">
            <TriangleAlert />
            Cobertura parcial de {coverage.map((i) => agents[i]).join(" e ")}.
            Pode haver alterações posteriores.
          </div>
        )}
        {data.length ? (
          <>
            <div className="note">
              <strong>
                <ChartNoAxesColumn size={17} />
                Resumo do dia
              </strong>
              <p>{digest}.</p>
              {pending.length > 0 && (
                <button
                  className="link"
                  onClick={() => open("decision", pending[0].i)}
                >
                  Revisar primeiro · {title(pending[0])}
                  <ArrowRight size={16} />
                </button>
              )}
            </div>
            {section("Entregas", rows(deliveries))}
            {section(
              "Decisões em aberto",
              rows(pending, "Nenhuma decisão em aberto."),
            )}
            {section(
              "Próximos passos",
              <div className="pad">
                {[...pending, ...deliveries].map((r) => (
                  <p key={r.i}>
                    <strong>{projects[r.p]}</strong> · {r.next}
                  </p>
                ))}
              </div>,
            )}
          </>
        ) : (
          <div className="empty">
            Não há registros desse projeto na data escolhida.
          </div>
        )}
      </>
    );
  }
  function detail(r) {
    let isOffline = s.off.includes(r.a);
    return (
      <>
        <div className="inline">
          <Tile p={r.p} />
          {projects[r.p]} · {goal(r)}
        </div>
        <h1>{type === "session" ? r.task : title(r)}</h1>
        {type === "decision" ? (
          <>
            <p>{desc(r)}</p>
            <div className="note">
              <strong>
                <Zap size={16} />
                {sort(r) === 2
                  ? "Tratada no hub"
                  : sort(r) === 1
                    ? "Decisão adiada"
                    : s.pin.includes(r.i)
                      ? "Marcada como urgente"
                      : top === r
                        ? "Por que decidir primeiro?"
                        : "Impacto da decisão"}
              </strong>
              <p>
                {sort(r) === 2
                  ? "Ainda não há confirmação de retomada."
                  : count(
                      links(r).length,
                      "tarefa bloqueada",
                      "tarefas bloqueadas",
                    ) +
                    " · " +
                    ago(r) +
                    ". " +
                    (links(r).length === 2
                      ? "Uma resposta libera o cálculo e os testes."
                      : "A fila considera urgência, tarefas bloqueadas e tempo de espera.")}
              </p>
            </div>
            <h3>Pedidos originais</h3>
            {links(r).map((x) => (
              <div className="block" key={x.i}>
                <div className="inline">
                  <Logo a={x.a} />
                  <strong>{agents[x.a]}</strong>
                  <small>{x.i === 0 ? "13:50" : x.t}</small>
                </div>
                <p>{x.quote}</p>
                <button className="link" onClick={() => open("session", x.i)}>
                  Retomar em {agents[x.a]}
                  <ArrowUpRight size={15} />
                </button>
              </div>
            ))}
            {links(r).length === 2 && (
              <button
                className="link"
                onClick={() => resolve(r, { split: true }, "Pedidos separados")}
              >
                <Split size={15} />
                Separar pedidos
              </button>
            )}
            <h3>Próximo passo</h3>
            <p>
              {links(r).length === 1 && r.i === 0
                ? "Defina se o frete entra no cálculo."
                : r.next}
            </p>
            {!sort(r) && (
              <button
                className="link"
                onClick={() =>
                  resolve(
                    r,
                    { pin: choice(s.pin, r.i) },
                    "Prioridade atualizada",
                  )
                }
              >
                <Pin size={15} />
                {s.pin.includes(r.i)
                  ? "Remover urgência"
                  : "Marcar como urgente"}
              </button>
            )}
            <div className="footer">
              <Btn primary on={() => treat(r)}>
                <Check />
                {sort(r) === 2 ? "Reabrir" : "Marcar como tratada"}
              </Btn>
              {sort(r) !== 2 && (
                <Btn
                  on={() => (sort(r) === 1 ? snooze(0) : open("snooze", r.i))}
                >
                  <Clock3 />
                  {sort(r) === 1 ? "Reativar" : "Adiar"}
                </Btn>
              )}
            </div>
          </>
        ) : (
          <>
            <div className="inline">
              <Logo a={r.a} />
              {agents[r.a]} · {r.old ? "Ontem" : "Hoje"}, {r.t}
            </div>
            {isOffline && (
              <div className="notice">
                Fonte desatualizada. Último registro disponível.
              </div>
            )}
            {type === "session" && (
              <>
                <h3>Sessão simulada</h3>
                <p>Você · {r.task}</p>
              </>
            )}
            <div className="block">
              <small>
                {agents[r.a]} · {r.id}
              </small>
              <p>{r.quote}</p>
              <code>{r.file}</code>
            </div>
            {r.kind && (
              <>
                <h3>Verificação</h3>
                <Status r={r} />
                <pre>{r.detail}</pre>
                <p>{r.next}</p>
              </>
            )}
            {r.child && (
              <details>
                <summary>Subagente · {r.child}</summary>
                <p>{r.detail}</p>
              </details>
            )}
            {type === "session" ? (
              <>
                <h3>Objetivo</h3>
                <div className="inline">
                  {goal(r)}
                  <button
                    aria-label="Editar objetivo"
                    className="icon"
                    onClick={() => open("edit", r.i)}
                  >
                    <Pencil />
                  </button>
                </div>
                <p>
                  Esta demonstração reproduz a sessão localmente. A referência é
                  fictícia.
                </p>
                <div className="footer">
                  <Btn on={() => copy(r.id)} primary>
                    <Copy />
                    Copiar referência
                  </Btn>
                  {r.age && !isOffline && (
                    <Btn
                      on={() => open("decision", group && r.i === 3 ? 0 : r.i)}
                    >
                      Ver decisão
                    </Btn>
                  )}
                </div>
              </>
            ) : (
              <div className="footer">
                <Btn primary on={() => open("session", r.i)}>
                  Abrir conversa
                  <ArrowUpRight />
                </Btn>
              </div>
            )}
          </>
        )}
      </>
    );
  }
  function contents() {
    if (["decision", "session", "evidence"].includes(type)) return detail(item);
    switch (type) {
      case "edit":
        return (
          <form
            onSubmit={(e) => {
              e.preventDefault();
              let name = e.target.elements.goal.value.trim();
              if (name) {
                patch(
                  { goals: { ...s.goals, [id]: name } },
                  "Objetivo alterado",
                );
                close();
              }
            }}
          >
            <p>
              Escolha um objetivo existente ou digite um novo para mover esta
              conversa.
            </p>
            <input
              list="goals"
              name="goal"
              defaultValue={goal(item)}
              required
              maxLength="60"
            />
            <datalist id="goals">
              {available
                .filter((r) => r.p === item.p)
                .map((r) => (
                  <option value={goal(r)} key={r.i} />
                ))}
            </datalist>
            <div className="footer">
              <Btn primary type="submit">
                Salvar
              </Btn>
            </div>
          </form>
        );
      case "snooze":
        return (
          <>
            <h2>{title(item)}</h2>
            <p>Quando esta decisão deve voltar à fila?</p>
            {["Em uma hora", "Amanhã às 9h"].map((n, i) => (
              <button
                className="row"
                key={n}
                onClick={() => {
                  let d = new Date();
                  d.setDate(d.getDate() + 1);
                  snooze(i ? d.setHours(9, 0, 0, 0) : Date.now() + 3600000);
                }}
              >
                <CalendarClock />
                {n}
              </button>
            ))}
            <h3>Outro horário</h3>
            <input
              aria-label="Data e hora"
              type="datetime-local"
              value={time}
              onChange={(e) => setTime(e.target.value)}
            />
            <div className="footer">
              <Btn
                primary
                isDisabled={!(Date.parse(time) > Date.now())}
                on={() => snooze(Date.parse(time))}
              >
                Confirmar adiamento
              </Btn>
            </div>
          </>
        );
      case "preview":
        return (
          <>
            <p>
              Confira a versão em Markdown. Trechos privados, caminhos locais e
              IDs foram omitidos.
            </p>
            <pre>{report}</pre>
            <div className="footer">
              <Btn primary on={() => copy(report)}>
                <Copy />
                Copiar Markdown
              </Btn>
            </div>
          </>
        );
      case "search":
        return (
          <>
            <input
              autoFocus
              value={lookup}
              onChange={(e) => setLookup(e.target.value)}
              placeholder="Buscar em conversas, objetivos e arquivos…"
            />
            <div className="filters">
              <select
                aria-label="Projeto"
                value={scope}
                onChange={(e) => setScope(+e.target.value)}
              >
                {options}
              </select>
            </div>
            {sessions(
              available.filter(
                (r) => (scope < 0 || scope === r.p) && matches(r, lookup),
              ),
            )}
          </>
        );
      case "activity":
        return timeline(changes);
      case "bell":
        return (
          <>
            {rows(queue, "Nenhuma decisão pendente.")}
            {rows(
              results.filter((r) => r.kind !== "good"),
              "Nenhuma entrega a verificar.",
            )}
            <button
              className="link"
              onClick={() => {
                patch({ read: true });
                end();
              }}
            >
              Marcar alertas como lidos
            </button>
          </>
        );
      case "sources":
        return (
          <>
            <p>
              Gerencie a simulação local. Nenhuma pasta ou conta real será
              acessada.
            </p>
            {agents.map((a, i) => (
              <button
                key={i}
                className="row"
                onClick={() =>
                  patch({
                    off: choice(s.off, i),
                    excluded: (s.excluded || []).filter((a) => a !== i),
                  })
                }
              >
                <Logo a={i} />
                <span className="grow">
                  <strong>{a}</strong>
                  <small>
                    {s.off.includes(i)
                      ? "Leitura interrompida"
                      : "Sincronizado às 14:32"}
                  </small>
                </span>
                <span className="link">
                  {s.off.includes(i) ? "Reconectar" : "Simular falha"}
                </span>
              </button>
            ))}
            <h3>Projetos locais</h3>
            {projects.map((p, i) => (
              <button
                key={i}
                className="row"
                onClick={() =>
                  s.hidden.includes(i)
                    ? patch({ hidden: choice(s.hidden, i) })
                    : open("remove", i)
                }
              >
                <Tile p={i} />
                <span className="grow">{p}</span>
                {s.hidden.includes(i) ? "Importar" : <Trash2 />}
              </button>
            ))}
            <div className="footer">
              <Btn on={() => open("demo")}>
                <FlaskConical />
                Configurar demonstração
              </Btn>
            </div>
          </>
        );
      case "remove":
        return (
          <>
            <p>
              Remover {projects[id]} do painel, das conversas e dos relatórios
              simulados? Você pode importar os exemplos novamente em Fontes.
            </p>
            <div className="footer">
              <Btn on={close}>Cancelar</Btn>
              <Btn
                primary
                on={() => {
                  const ids = R.filter((r) => r.p !== id).map((r) => r.i),
                    keep = (a) => a.filter((i) => ids.includes(i)),
                    purge = (obj) =>
                      Object.fromEntries(
                        Object.entries(obj).filter(([k]) => ids.includes(+k)),
                      );
                  patch({
                    hidden: choice(s.hidden, id),
                    goals: purge(s.goals),
                    snooze: purge(s.snooze),
                    pin: keep(s.pin),
                    done: keep(s.done),
                    split: id === 0 ? false : s.split,
                  });
                  go(0);
                }}
              >
                Remover projeto
              </Btn>
            </div>
          </>
        );
      case "demo":
        return (
          <>
            <Mark />
            <h1>Conheça o AIHub</h1>
            <p>
              Explore um dia de trabalho com dados fictícios. Suas alterações
              ficam neste navegador. O relógio das atividades está fixado em 17
              de dezembro, às 14:32. Adiamentos usam seu horário local.
            </p>
            <div className="block">
              <strong>Comece pela decisão prioritária</strong>
              <p>
                Compare os pedidos de Claude Code e Codex, verifique uma entrega
                e gere o relatório do dia.
              </p>
            </div>
            <div className="actions">
              <Btn
                primary
                on={() => {
                  setup({ off: [], hidden: [] });
                  open("setup");
                }}
              >
                Simular primeiro acesso
                <ArrowRight />
              </Btn>
              <Btn
                on={() => {
                  set(fresh);
                  go(0);
                  setPeriod(0);
                  msg("Demonstração restaurada");
                }}
              >
                <RefreshCw />
                Reiniciar
              </Btn>
            </div>
          </>
        );
      case "setup":
      case "pick": {
        let key = type === "setup" ? "off" : "hidden",
          arr = key === "off" ? agents : projects;
        return (
          <>
            <p>
              {key === "off"
                ? "1 de 2 · Escolha as fontes simuladas para leitura de conversas e eventos."
                : "2 de 2 · Escolha os projetos de exemplo para importar."}
            </p>
            {arr.map((n, i) => (
              <label key={n} className="row">
                <input
                  type="checkbox"
                  checked={!demo[key].includes(i)}
                  onChange={() =>
                    setup({ ...demo, [key]: choice(demo[key], i) })
                  }
                />
                {n}
              </label>
            ))}
            <p>
              A configuração substitui as alterações atuais da demonstração.
            </p>
            <Btn
              primary
              isDisabled={arr.length === demo[key].length}
              on={() => {
                if (key === "off") open("pick");
                else {
                  set({ ...fresh, ...demo, excluded: demo.off });
                  go(0);
                  setPeriod(0);
                  msg("Importação simulada concluída");
                }
              }}
            >
              {key === "off" ? "Continuar" : "Importar exemplos"}
            </Btn>
          </>
        );
      }
    }
  }
  const labels = {
    session: "Conversa",
    decision: "Detalhes da decisão",
    evidence: "Evidências da entrega",
    edit: "Alterar objetivo",
    search: "Buscar",
    snooze: "Adiar decisão",
    bell: "Notificações",
    sources: "Fontes e projetos",
    demo: "Demonstração",
    setup: "Conectar fontes",
    pick: "Selecionar projetos",
    activity: "Atividade dos agentes",
    preview: "Prévia do relatório",
    remove: "Remover projeto",
  };
  return (
    <div className={"shell " + (mobile ? "mobile" : "")}>
      <main>
        <div className="statusLine">
          <button className="sourceState" onClick={() => open("sources")}>
            <i className={"dot " + (s.off.length ? "down" : "")} />
            {s.off.length ? "Dados parciais" : "Claude Code e Codex conectados"}
            {!s.off.length && <span> · Atualizado às 14:32</span>}
            <ArrowRight size={13} />
          </button>
          <button className="tryDemo" onClick={() => open("demo")}>
            Demonstração
          </button>
        </div>
        {mobile && (
          <button
            className="scrim"
            aria-label="Fechar navegação"
            onClick={() => setMobile(false)}
          />
        )}
        <header>
          <button className="brand" onClick={() => go(0)}>
            <Mark />
            AIHub
          </button>
          <nav aria-label="Principal">
            {pages.map((n, i) => (
              <button
                key={n}
                onClick={() => go(i)}
                className={"nav " + (page === i ? "active" : "")}
                aria-current={page === i ? "page" : undefined}
              >
                {n}
                {i === 1 && len > 0 && <em>{len}</em>}
              </button>
            ))}
          </nav>
          <div className="tools">
            <button
              className="icon"
              aria-label="Buscar"
              title="Buscar (⌘ K)"
              onClick={find}
            >
              <Search />
            </button>
            <Themes />
            <button
              className="icon bell"
              aria-label="Notificações"
              onClick={() => open("bell")}
            >
              <Bell />
              {!s.read && len + verify > 0 && <i />}
            </button>
            <button
              className="profile"
              aria-label="Breno Lopes, gerenciar fontes"
              title="Breno Lopes · Fontes e projetos"
              onClick={() => open("sources")}
            >
              BL
            </button>
            <button
              className="icon hamburger"
              aria-expanded={mobile}
              aria-label="Alternar navegação"
              onClick={() => setMobile(!mobile)}
            >
              {mobile ? <X /> : <Menu />}
            </button>
          </div>
        </header>
        <article>
          {!!s.off.length && (
            <button className="notice" onClick={() => open("sources")}>
              <TriangleAlert />
              {s.off.map((i) => agents[i]).join(" e ")} sem atualização.
              Decisões afetadas estão suspensas. Gerenciar fontes
              <ChevronRight />
            </button>
          )}
          {page === 0 ? (
            dashboard()
          ) : page === 1 ? (
            <>
              <div className="heading">
                <div>
                  <h1>Decisões</h1>
                  <p>
                    Urgência, tarefas bloqueadas e tempo de espera definem a
                    ordem.
                  </p>
                </div>
              </div>
              {tabs(
                ["Pendentes", "Adiadas", "Tratadas"].map(
                  (x, i) =>
                    x + " (" + ds.filter((r) => sort(r) === i).length + ")",
                ),
              )}
              {section(
                ["Aguardando você", "Adiadas até", "Tratadas no hub"][tab],
                rows(
                  ds.filter((r) => sort(r) === tab),
                  "Nenhuma decisão nesta lista.",
                ),
              )}
              {tab === 2 && (
                <p>
                  Marcar como tratada não confirma que o agente retomou a
                  tarefa.
                </p>
              )}
            </>
          ) : page === 2 ? (
            projectsPage()
          ) : (
            reports()
          )}
        </article>
      </main>
      {type && (
        <Modal
          key={stack.length}
          close={close}
          wide={[
            "search",
            "snooze",
            "demo",
            "edit",
            "remove",
            "setup",
            "pick",
          ].includes(type)}
        >
          <div className="modalTop">
            {stack.length > 1 && (
              <button className="icon" aria-label="Voltar" onClick={close}>
                <ArrowLeft />
              </button>
            )}
            {labels[type]}
            <div className="spacer" />
            <button className="icon" aria-label="Fechar" onClick={end}>
              <X />
            </button>
          </div>
          {contents()}
          {toast && <div className="feedback">{toast.text}</div>}
        </Modal>
      )}
      {toast && !type && (
        <div className="feedback" role="status">
          {toast.text}
          {toast.undo && (
            <button
              onClick={() => {
                set(toast.undo);
                notify(null);
              }}
            >
              Desfazer
            </button>
          )}
        </div>
      )}
    </div>
  );
}
createRoot(document.getElementById("root")).render(<App />);
