/* SPDX-License-Identifier: MIT */
const observationEligibility = {
    true: {symbol: "✓", label: "Eligible for an observed contribution"},
    false: {symbol: "⊘", label: "Ineligible for an observed contribution"},
};

function observationVisitStyles(nodes, visits, palette) {
    const byNode = new Map();
    const nodeIDs = new Set(nodes.map(node => node.id));
    const roleFields = [
        ["outcome", "outcome_node"], ["auxiliary", "auxiliary_node"],
        ["recording", "recording_node"], ["record", "record_node"],
    ];
    for (const visit of visits) {
        if (!visit || !Number.isFinite(visit.time)) continue;
        const name = visit.status === "observed" ? "recorded" : visit.status;
        const status = Object.hasOwn(palette.statuses, name) ?
            palette.statuses[name] : null;
        const hasRecord = nodeIDs.has(visit.record_node);
        for (const [role, field] of roleFields) {
            const id = visit[field];
            if (!nodeIDs.has(id)) continue;
            const reference = role === "outcome" && !hasRecord;
            const record = role === "record" || reference;
            const recordStatus = record ? status : null;
            const eligibility = record && visit.selected === true &&
                typeof visit.eligible === "boolean" ? observationEligibility[visit.eligible] : null;
            const entry = {role, reference, status: recordStatus, time: visit.time,
                eligibility,
                returned: Boolean(recordStatus && visit.returned === true),
                selected: visit.selected === true};
            if (!byNode.has(id)) byNode.set(id, []);
            byNode.get(id).push(entry);
        }
    }
    return new Map(Array.from(byNode, ([id, entries]) => {
        const roles = [...new Set(entries.map(entry => entry.role))];
        const roleStyles = roles.map(role => palette.roles[role]);
        const base = roleStyles[0];
        const selected = entries.some(entry => entry.selected);
        const statuses = [...new Set(entries.map(entry => entry.status).filter(Boolean))];
        const eligibility = [...new Set(entries.map(entry => entry.eligibility).filter(Boolean))];
        const one = entries.length === 1 ? entries[0] : null;
        const direct = one && !(one.reference && (one.status || one.eligibility));
        const visitSuffix = entry => (entry.status?.suffix ?? "") +
            (entry.eligibility ? " " + entry.eligibility.symbol : "");
        const details = entries.map(entry => {
            const role = palette.roles[entry.role].role_label;
            const status = entry.status ?
                `, ${entry.reference ? "reference record " : ""}${entry.status.status_label.toLowerCase()}` : "";
            const returned = entry.returned ? ", recording resumed" : "";
            const eligible = entry.eligibility ? ", " + entry.eligibility.label.toLowerCase() : "";
            return `${role} at t = ${entry.time}${status}${returned}${entry.selected ? ", selected visit" : ""}${eligible}`;
        });
        const tokens = entries.map(entry => {
            const role = roles.length > 1 ? palette.roles[entry.role].role_label + " " : "";
            const token = `${role}t=${entry.time}${visitSuffix(entry)}`;
            return entry.selected ? `[${token}]` : token;
        });
        const reference = entries.some(entry => entry.reference && (entry.status || entry.eligibility));
        return [id, {...base, selected, roles: roleStyles, statuses, eligibility, details,
            color: roles.length === 1 ? base.color : "#ffffff",
            strokecolor: direct ? one.status?.strokecolor ?? base.strokecolor : base.strokecolor,
            strokewidth: selected ? palette.selected_width : base.strokewidth,
            suffix: direct ? visitSuffix(one) :
                (reference && roles.length === 1 ? " · ref. " : " · ") + tokens.join(" "),
            bracket: Boolean(direct && selected),
        }];
    }));
}

function mountStudio(host, commands, responses, observation = null, observationPalette = null) {
    const ns = "http://www.w3.org/2000/svg";
    const controller = new AbortController();
    const listen = (element, event, callback, options) =>
        element.addEventListener(event, callback, options ? {...options, signal:controller.signal} : {signal:controller.signal});
    const html = (tag, label) => {
        const element = document.createElement(tag);
        if (label) element.textContent = label;
        return element;
    };
    const svg = (tag, attributes = {}) => {
        const element = document.createElementNS(ns, tag);
        set(element, attributes);
        return element;
    };
    const set = (element, attributes) => {
        for (const [key, value] of Object.entries(attributes)) element.setAttribute(key, value);
    };
    const toolbar = html("div");
    toolbar.className = "dag-studio-toolbar";
    const status = html("output");
    status.setAttribute("aria-live", "polite");
    const mathRow = html("div");
    mathRow.className = "dag-studio-math-panel";
    mathRow.setAttribute("aria-label", "Structural and identification equations");
    let scmAllOpen = false;
    const previewStatus = html("output");
    previewStatus.setAttribute("aria-live", "polite");
    const canvas = svg("svg", {viewBox:"-6 -4 12 8", role:"group", "aria-label":"Causal graph"});
    canvas.classList.add("dag-studio-canvas");
    const defs = svg("defs");
    const prefix = "arrow-" + crypto.randomUUID();
    for (const [colour, suffix] of [["#485464","regular"],["#977653","blocked"],["#2a7f62","causal"],["#ad344c","open"],["#527088","ghost"]]) {
        const marker = svg("marker", {id:prefix + "-" + suffix, viewBox:"0 0 10 10", refX:9, refY:5,
            markerWidth:6, markerHeight:6, orient:"auto-start-reverse"});
        marker.append(svg("path", {d:"M 0 0 L 10 5 L 0 10 z", fill:colour}));
        defs.append(marker);
    }
    const links = svg("g");
    const vertices = svg("g");
    const ghost = svg("line", {class:"dag-studio-ghost", "vector-effect":"non-scaling-stroke", visibility:"hidden",
        "marker-end":"url(#" + prefix + "-ghost)"});
    canvas.append(defs, links, ghost, vertices);
    canvas.setAttribute("aria-description","Drag an unselected node (or hold Shift) to connect, tap to select and drag to move, double-tap canvas to add a node.");
    let state;
    let selectedNode, selectedEdge, mode, drag, pan, pinch, frame, pending;
    let lastCanvasTap = null;
    let lastTouchAddAt = 0;
    let sequence = 0;
    let latestPreview = 0;
    let radius = 0.3;
    let hovered = null;
    let dirty = false;
    let visitStyles = new Map();
    let viewBox = {x:-6, y:-4, w:12, h:8};
    const touches = new Map();
    const MIN_VIEWBOX = 1.2;
    const MAX_VIEWBOX = 200;
    function button(container, label, callback) {
        const control = html("button",label);
        control.type = "button";
        listen(control,"click",callback);
        container.append(control);
        return control;
    }
    const add = button(toolbar,"Add node",() => {
        mode = mode === "add" ? null : "add";
        add.setAttribute("aria-pressed", Boolean(mode));
    });
    const edgeType = html("select");
    edgeType.setAttribute("aria-label","Edge type");
    for (const [label,value] of [
        ["Directed edge","Directed"],
        ["Directed (lag 1)","Directed:1"],
        ["Directed (lag 2)","Directed:2"],
        ["Bidirected edge","Bidirected"],
    ]) {
        const option = html("option",label);
        option.value = value;
        edgeType.append(option);
    }
    function edgeParams() {
        const raw = edgeType.value;
        if (raw.startsWith("Directed:")) return {type:"Directed",lag:parseInt(raw.split(":")[1],10)};
        return {type:raw};
    }
    toolbar.append(edgeType);
    const estimand = html("select");
    estimand.setAttribute("aria-label","Target estimand");
    for (const [label,value] of [["Total effect","total"],["Direct effect","direct"],["Indirect effect","indirect"]]) {
        const option = html("option",label);
        option.value = value;
        estimand.append(option);
    }
    listen(estimand,"change",() => send("set_estimand",{estimand:estimand.value}));
    toolbar.append(estimand);
    const undo = button(toolbar,"Undo",() => send("undo"));
    const redo = button(toolbar,"Redo",() => send("redo"));
    const zoomGroup = html("div");
    zoomGroup.className = "dag-studio-zoom-group";
    zoomGroup.setAttribute("role","group");
    zoomGroup.setAttribute("aria-label","Zoom and fit");
    const zoomOut = button(zoomGroup,"−",() => zoomBy(1.2));
    zoomOut.title = "Zoom out";
    zoomOut.setAttribute("aria-label","Zoom out");
    const zoomFit = button(zoomGroup,"•",() => { fit(); draw(); fitObservationLabels(); });
    zoomFit.title = "Fit graph";
    zoomFit.setAttribute("aria-label","Fit graph");
    const zoomIn = button(zoomGroup,"+",() => zoomBy(1 / 1.2));
    zoomIn.title = "Zoom in";
    zoomIn.setAttribute("aria-label","Zoom in");
    toolbar.append(zoomGroup);
    const exportSelect = html("select");
    exportSelect.className = "dag-studio-export";
    exportSelect.setAttribute("aria-label","Export graph");
    const exportPlaceholder = html("option","Export");
    exportPlaceholder.value = "";
    exportPlaceholder.disabled = true;
    exportPlaceholder.selected = true;
    exportPlaceholder.defaultSelected = true;
    exportPlaceholder.hidden = true;
    exportSelect.append(exportPlaceholder);
    for (const [label,value] of [["SVG","svg"],["PDF","pdf"],["PNG","png"]]) {
        const option = html("option",label);
        option.value = value;
        exportSelect.append(option);
    }
    listen(exportSelect,"change",() => {
        const format = exportSelect.value;
        exportSelect.value = "";
        if (format === "svg") send("export_svg");
        else if (format === "pdf") send("export_pdf");
        else if (format === "png") exportPng();
    });
    toolbar.append(exportSelect);

    const controls = html("div");
    controls.className = "dag-studio-toolbar";
    const label = html("input");
    label.placeholder = "Node label";
    label.setAttribute("aria-label","Node label");
    listen(label,"change",() => {
        if (selectedNode) send("rename_node",{id:selectedNode,label:label.value});
    });
    controls.append(label);
    const roleButtons = {};
    for (const [role,title] of [["exposure","Exposure"],["outcome","Outcome"],["conditioning","Condition"],
                                ["latent","Latent"],["intervention_preview","Preview do(·)"]]) {
        roleButtons[role] = button(controls,title,() => {
            if (selectedNode) send("toggle_role",{id:selectedNode,role});
        });
    }
    const remove = button(controls,"Remove",() => {
        if (selectedNode) send("remove_node",{id:selectedNode});
        else if (selectedEdge) send("remove_edge",selectedEdge);
    });
    listen(window,"keydown",event => {
        if (event.key !== "Delete" && event.key !== "Backspace") return;
        const target = event.target;
        if (target && (target.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(target.tagName))) return;
        if (selectedNode) {
            event.preventDefault();
            send("remove_node",{id:selectedNode});
        } else if (selectedEdge) {
            event.preventDefault();
            send("remove_edge",selectedEdge);
        }
    });

    const drawer = html("details");
    drawer.className = "dag-studio-code-drawer";
    drawer.append(html("summary","Graph code"));
    const codeType = html("select");
    codeType.setAttribute("aria-label","Graph code format");
    for (const value of ["Julia","DAGitty"]) codeType.append(html("option",value));
    const code = html("textarea");
    code.rows = 12;
    code.spellcheck = false;
    code.setAttribute("aria-label","Graph code");
    const codeStatus = html("output");
    listen(code,"input",() => { dirty = true; });
    listen(codeType,"change",() => { dirty = false; updateCode(); });
    drawer.append(codeType);
    button(drawer,"Apply code",() => send(codeType.value === "Julia" ? "import_julia" : "import_dagitty",
                                         {code:code.value}));
    button(drawer,"Reset code",() => { dirty = false; updateCode(); });
    drawer.append(code,codeStatus);
    host.classList.add("dag-studio");
    const hint = html("p","Drag node to connect · tap to select, then drag to move · double-tap canvas to add node");
    hint.className = "dag-studio-hint";
    const legend = html("div");
    legend.className = "dag-studio-legend";
    legend.setAttribute("aria-label","Diagram legend");
    const nodeLegend = (cls, text) => {
        const item = html("span");
        item.className = "dag-studio-legend-item";
        const icon = svg("svg", {viewBox:"0 0 18 18", width:"16", height:"16", "aria-hidden":"true"});
        const group = svg("g", {class:"dag-studio-node " + cls});
        group.append(svg("circle", {cx:"9", cy:"9", r:"6"}));
        icon.append(group);
        item.append(icon, html("span", text));
        return item;
    };
    const edgeLegend = (cls, text) => {
        const item = html("span");
        item.className = "dag-studio-legend-item";
        const icon = svg("svg", {viewBox:"0 0 26 12", width:"24", height:"12", "aria-hidden":"true"});
        icon.append(svg("line", {x1:"1", y1:"6", x2:"25", y2:"6", class:"dag-studio-link " + cls}));
        if (cls === "removed") {
            const cut = svg("path", {class:"dag-studio-cut-mark", d:"M 10 3 L 16 9 M 10 9 L 16 3"});
            cut.style.strokeWidth = "2";
            icon.append(cut);
        }
        item.append(icon, html("span", text));
        return item;
    };
    legend.append(
        nodeLegend("exposure", "Exposure"),
        nodeLegend("outcome", "Outcome"),
        nodeLegend("conditioned", "Conditioned"),
        nodeLegend("latent", "Latent"),
        edgeLegend("causal", "Causal path"),
        edgeLegend("open", "Biasing path"),
        edgeLegend("blocked", "Blocked path"),
        edgeLegend("removed", "do(·) severed"),
    );
    const observationLegend = html("div");
    observationLegend.className = "dag-studio-legend";
    observationLegend.setAttribute("aria-label", "Observation legend");
    observationLegend.hidden = true;
    host.append(toolbar,hint,canvas,legend,observationLegend,controls,status,mathRow,previewStatus,drawer);

    const points = new Map();
    const nodeElements = new Map();
    let edgeElements = [];
    function hasObservation() {
        return visitStyles.size > 0 || (observation && Object.keys(observation).length > 0);
    }

    function setViewBox(x, y, w, h) {
        if (![x, y, w, h].every(Number.isFinite)) return;
        const cw = Math.min(MAX_VIEWBOX, Math.max(MIN_VIEWBOX, w));
        const ch = Math.min(MAX_VIEWBOX, Math.max(MIN_VIEWBOX, h));
        viewBox = {x, y, w:cw, h:ch};
        canvas.setAttribute("viewBox", `${x} ${y} ${cw} ${ch}`);
    }

    function svgScale(vb = viewBox, rect = canvas.getBoundingClientRect()) {
        if (!rect || rect.width <= 0 || rect.height <= 0 || vb.w <= 0 || vb.h <= 0) return 0;
        return Math.min(rect.width / vb.w, rect.height / vb.h);
    }

    function panBy(dx, dy, base = viewBox) {
        const scale = svgScale(base);
        if (scale <= 0) return;
        setViewBox(base.x - dx / scale, base.y - dy / scale, base.w, base.h);
    }

    function zoomBy(factor, clientX, clientY) {
        if (!Number.isFinite(factor) || factor <= 0 || factor === 1) return;
        let clamped = factor;
        if (clamped < 1) {
            const minFactor = Math.max(MIN_VIEWBOX / viewBox.w, MIN_VIEWBOX / viewBox.h);
            if (minFactor >= 1) return;
            clamped = Math.max(clamped, minFactor);
        } else {
            const maxFactor = Math.min(MAX_VIEWBOX / viewBox.w, MAX_VIEWBOX / viewBox.h);
            if (maxFactor <= 1) return;
            clamped = Math.min(clamped, maxFactor);
        }
        let anchorX = viewBox.x + viewBox.w / 2;
        let anchorY = viewBox.y + viewBox.h / 2;
        if (Number.isFinite(clientX) && Number.isFinite(clientY)) {
            const rect = canvas.getBoundingClientRect();
            const scale = svgScale(viewBox, rect);
            if (scale > 0) {
                const offsetX = (rect.width - viewBox.w * scale) / 2;
                const offsetY = (rect.height - viewBox.h * scale) / 2;
                anchorX = viewBox.x + (clientX - rect.left - offsetX) / scale;
                anchorY = viewBox.y + (clientY - rect.top - offsetY) / scale;
            }
        }
        const nw = viewBox.w * clamped;
        const nh = viewBox.h * clamped;
        const nx = anchorX - (anchorX - viewBox.x) * clamped;
        const ny = anchorY - (anchorY - viewBox.y) * clamped;
        setViewBox(nx, ny, nw, nh);
    }

    function fit() {
        canvas.classList.toggle("observation-canvas", Boolean(hasObservation()));
        if (!state.nodes.length) {
            radius = 0.3;
            setViewBox(-6, -4, 12, 8);
            return;
        }
        const xs = state.nodes.map(n=>n.position[0]);
        const ys = state.nodes.map(n=>-n.position[1]);
        const left = Math.min(...xs), top = Math.min(...ys);
        const span = Math.max(Math.max(...xs)-left, Math.max(...ys)-top, 4);
        radius = span * 0.035;
        const padding = span * 0.15;
        const width = Math.max(Math.max(...xs)-left,span/2);
        const height = Math.max(Math.max(...ys)-top,span/2);
        setViewBox(left-padding, top-padding, width+2*padding, height+2*padding);
    }

    function fitObservationLabels() {
        if (!hasObservation() || !state.nodes.length) return;
        const {x, y, w, h} = viewBox;
        const bounds = vertices.getBBox();
        const left = Math.min(x, bounds.x - radius);
        const top = Math.min(y, bounds.y - radius);
        const right = Math.max(x + w, bounds.x + bounds.width + radius);
        const bottom = Math.max(y + h, bounds.y + bounds.height + radius);
        setViewBox(left, top, right - left, bottom - top);
    }

    function observationStyle(id) {
        return visitStyles.get(id) ??
            (observation && Object.hasOwn(observation, id) ? observation[id] : null);
    }

    function renderObservationLegend() {
        observationLegend.replaceChildren();
        const styles = state.nodes.map(node => observationStyle(node.id)).filter(Boolean);
        observationLegend.hidden = styles.length === 0;
        const roles = new Set();
        const statuses = new Set();
        const eligibility = new Set();
        for (const style of styles) {
            for (const legendRole of style.roles ?? [style]) {
                if (roles.has(legendRole.role_label)) continue;
                const item = nodeLegend("observation", legendRole.role_label);
                item.style.setProperty("--observation-fill", legendRole.color);
                observationLegend.append(item);
                roles.add(legendRole.role_label);
            }
            for (const status of style.statuses ?? [style]) {
                if (!status.status_label || statuses.has(status.status_label)) continue;
                observationLegend.append(html("span", `${status.suffix.trim()} ${status.status_label}`));
                statuses.add(status.status_label);
            }
            for (const item of style.eligibility ?? []) eligibility.add(item);
        }
        if (styles.some(style => style.selected)) {
            observationLegend.append(html("span", "[ ] Selected visit"));
        }
        for (const item of eligibility) {
            observationLegend.append(html("span", `${item.symbol} ${item.label}`));
        }
    }

    function render() {
        links.replaceChildren();
        vertices.replaceChildren();
        points.clear();
        nodeElements.clear();
        edgeElements = state.edges.map(edge => {
            const colour = "regular";
            const line = svg("path",{class:"dag-studio-link " + colour, "vector-effect":"non-scaling-stroke",
                "marker-end":"url(#" + prefix + "-" + colour + ")"});
            if (edge.type === "Bidirected") line.setAttribute("marker-start","url(#" + prefix + "-" + colour + ")");
            const isRemoved = state.query.intervention_preview.includes(edge.dst) ||
                (edge.type === "Bidirected" && state.query.intervention_preview.includes(edge.src));
            if (isRemoved) {
                line.classList.add("removed");
            }
            if (state.query.latent.includes(edge.src) || state.query.latent.includes(edge.dst)) {
                line.classList.add("latent-edge");
            }
            line.classList.toggle("selected",Boolean(sameEdge(selectedEdge,edge)));
            const hit = svg("path",{class:"dag-studio-hit","vector-effect":"non-scaling-stroke"});
            const cut = isRemoved ? svg("path",{class:"dag-studio-cut-mark","vector-effect":"non-scaling-stroke"}) : null;
            const selectEdge = e => {
                if (e.pointerType === "touch" && touches.size > 1) return;
                e.stopPropagation();
                lastCanvasTap = null;
                selectedNode = null;
                selectedEdge = edge;
                updateControls();
                for (const [other,shape] of edgeElements) shape.classList.toggle("selected",sameEdge(other,edge));
            };
            line.addEventListener("pointerdown",selectEdge);
            hit.addEventListener("pointerdown",selectEdge);
            if (cut) links.append(hit,line,cut);
            else links.append(hit,line);
            return [edge,line,hit,cut];
        });
        for (const node of state.nodes) {
            const id = node.id;
            points.set(id,{x:node.position[0],y:-node.position[1]});
            const group = svg("g", {"data-node":id,tabindex:0,role:"button","aria-label":node.label});
            group.classList.add("dag-studio-node");
            if (state.query.exposure.includes(id)) group.classList.add("exposure");
            if (state.query.outcome.includes(id)) group.classList.add("outcome");
            if (state.query.latent.includes(id)) group.classList.add("latent");
            if (state.query.conditioning.includes(id)) group.classList.add("conditioned");
            const circle = svg("circle",{"vector-effect":"non-scaling-stroke"});
            const text = svg("text",{"text-anchor":"middle","pointer-events":"none"});
            const style = observationStyle(id);
            let display = node.label;
            if (style) {
                group.classList.add("observation");
                group.style.setProperty("--observation-fill", style.color);
                group.style.setProperty("--observation-stroke", style.strokecolor);
                group.style.setProperty("--observation-width", style.strokewidth);
                display += style.suffix;
                if (style.bracket ?? style.selected) display = `[${display}]`;
                const details = style.details ?? [style.role_label, style.status_label,
                    style.selected ? "Selected visit" : ""];
                const description = [node.label, ...details].filter(Boolean).join(", ");
                group.setAttribute("aria-label", description);
                const title = svg("title");
                title.textContent = description;
                group.append(title);
            }
            text.textContent = display;
            group.append(circle,text);
            group.addEventListener("keydown",event => {
                if (event.key === "Enter" || event.key === " ") {
                    event.preventDefault();
                    select(id);
                }
            });
            vertices.append(group);
            nodeElements.set(id,{group,circle,text,display});
        }
        if (!nodeElements.has(selectedNode)) selectedNode = null;
        if (!state.edges.some(edge=>sameEdge(selectedEdge,edge))) selectedEdge = null;
        draw();
        highlight(state.identification);
        updateControls();
        updateCode();
        status.textContent = describe(state.identification);
        renderMath(state.identification);
        renderObservationLegend();
    }

    function renderMath(identification) {
        mathRow.replaceChildren();
        if (!state || !state.nodes.length) return;
        const mml = "http://www.w3.org/1998/Math/MathML";
        const m = (tag, ...children) => {
            const el = document.createElementNS(mml, tag);
            for (const c of children) el.append(typeof c === "string" ? document.createTextNode(c) : c);
            return el;
        };
        const mi = text => m(text.length === 1 ? "mi" : "mtext", text);
        const mo = text => m("mo", text);
        const mrow = (...children) => m("mrow", ...children);
        const listNodes = nodes => {
            const items = [];
            nodes.forEach((n, i) => {
                if (i) items.push(mo(","));
                items.push(n);
            });
            return mrow(...items);
        };
        const listRow = names => listNodes(names.map(mi));
        const paren = (...inner) => mrow(mo("("), ...inner, mo(")"));
        const bracket = (...inner) => mrow(mo("["), ...inner, mo("]"));
        const prob = (...inner) => mrow(m("mi", "P"), paren(...inner));
        const expOp = (sub, ...inner) => mrow(
            sub ? m("msub", m("mi", "𝔼"), sub) : m("mi", "𝔼"),
            bracket(...inner),
        );
        const doOp = names => mrow(m("mtext", "do"), paren(listRow(Array.isArray(names) ? names : [names])));
        const sumOver = names => m("msub", mo("∑"), listRow(names));
        const texVar = s => s.length === 1 ? s : "\\text{" + s.replace(/([\\{}#$%&_^~])/g, "\\$1") + "}";
        const lowerVal = s => s.length === 1 ? s.toLowerCase() : s;
        const texLower = s => texVar(lowerVal(s));
        const addMathItem = (labelText, expr, latex) => {
            const row = html("div");
            row.className = "dag-studio-math-row";
            const tag = html("span", labelText);
            tag.className = "dag-studio-math-label";
            const exprBox = html("div");
            exprBox.className = "dag-studio-math";
            const math = m("math", expr);
            math.setAttribute("display", "inline");
            exprBox.append(math);
            const copyBtn = button(row, "LaTeX", () => {
                if (!latex || !navigator.clipboard) return;
                navigator.clipboard.writeText(latex).then(() => {
                    copyBtn.textContent = "Copied";
                    setTimeout(() => { copyBtn.textContent = "LaTeX"; }, 1200);
                });
            });
            copyBtn.className = "dag-studio-copy-latex";
            copyBtn.setAttribute("aria-label", "Copy " + labelText + " LaTeX");
            row.prepend(tag, exprBox);
            mathRow.append(row);
        };

        const name = id => state.nodes.find(node => node.id === id)?.label || id;
        const nodeMeta = id => state.nodes.find(node => node.id === id)?.metadata || {};
        const latentSet = new Set(state.query?.latent || []);
        const intervened = state.query?.intervention_preview || [];
        const intervenedSet = new Set(intervened);
        const hasLag = state.edges.some(e => e.type === "Directed" && e.lag != null && e.lag > 0);
        // Per-node temporal_support (issue #6): scm_notation.js must load before studio.js.
        if (typeof DAGMakieScmNotation === "undefined") {
            throw new Error("DAGMakieScmNotation must be loaded before studio.js (see studio_js_assets()).");
        }
        const timeIndexesId = id =>
            DAGMakieScmNotation.timeIndexesNode(nodeMeta(id).temporal_support, hasLag);
        const varMml = (id, lag) => {
            const lbl = name(id);
            if (!timeIndexesId(id)) return mi(lbl);
            const sub = lag && lag > 0 ? mrow(m("mi", "t"), mo("−"), m("mn", String(lag))) : m("mi", "t");
            return m("msub", mi(lbl), sub);
        };
        const varTex = (id, lag) =>
            DAGMakieScmNotation.formatVarTex(name(id), lag, timeIndexesId(id), texVar);
        const scmEqFor = id => {
            const lbl = name(id);
            if (intervenedSet.has(id)) {
                const rhsLbl = lowerVal(lbl);
                return {
                    mml: mrow(varMml(id, 0), mo(":="), mi(rhsLbl)),
                    tex: varTex(id, 0) + " := " + texVar(rhsLbl),
                };
            }
            const argMml = [];
            const argTex = [];
            const seenParents = new Set();
            for (const edge of state.edges) {
                if (edge.type === "Directed" && edge.dst === id) {
                    const lag = edge.lag || 0;
                    const key = edge.src + "@" + lag;
                    if (seenParents.has(key)) continue;
                    seenParents.add(key);
                    // Parent time index follows the parent's support, not a graph-wide flag.
                    argMml.push(varMml(edge.src, lag));
                    argTex.push(varTex(edge.src, lag));
                }
            }
            const seenBi = new Set();
            for (const edge of state.edges) {
                if (edge.type === "Bidirected" && (edge.src === id || edge.dst === id)) {
                    const other = edge.src === id ? edge.dst : edge.src;
                    const pair = [lbl, name(other)].sort();
                    const key = pair.join(",");
                    if (seenBi.has(key)) continue;
                    seenBi.add(key);
                    argMml.push(m("msub", m("mi", "U"), listRow(pair)));
                    argTex.push("U_{" + pair.map(texVar).join(",") + "}");
                }
            }
            const lhsTimed = timeIndexesId(id);
            const uSub = lhsTimed ? mrow(mi(lbl), mo(","), m("mi", "t")) : mi(lbl);
            argMml.push(m("msub", m("mi", "U"), uSub));
            argTex.push(DAGMakieScmNotation.formatDisturbanceTex(lbl, lhsTimed, texVar));
            return {
                mml: mrow(varMml(id, 0), mo(":="), m("msub", m("mi", "f"), mi(lbl)), paren(listNodes(argMml))),
                tex: varTex(id, 0) + " := f_{" + texVar(lbl) + "}(" + argTex.join(", ") + ")",
            };
        };

        // 1. Structural (SCM) row: focused on selected node, outcome, or system
        const scmTargets = [];
        for (const id of intervened) {
            if (!scmTargets.includes(id)) scmTargets.push(id);
        }
        const hasSelected = Boolean(selectedNode && !latentSet.has(selectedNode));
        const hasOutcome = Boolean(state.query?.outcome?.[0] && !latentSet.has(state.query.outcome[0]));
        const focusId = hasSelected ? selectedNode : (hasOutcome ? state.query.outcome[0] : null);
        const scmLabel = hasSelected ? "SCM (selected)" : (hasOutcome ? "SCM (outcome)" : "SCM (system)");
        if (focusId) {
            if (!scmTargets.includes(focusId)) scmTargets.push(focusId);
        } else {
            for (const node of state.nodes) {
                if (!latentSet.has(node.id) && !scmTargets.includes(node.id)) scmTargets.push(node.id);
                if (scmTargets.length >= 6) break;
            }
        }
        if (scmTargets.length) {
            const eqs = scmTargets.map(scmEqFor);
            const mmlParts = [];
            eqs.forEach((eq, i) => {
                if (i) mmlParts.push(mo(";"), m("mspace", ""));
                mmlParts.push(eq.mml);
            });
            addMathItem(scmLabel, mrow(...mmlParts), eqs.map(eq => eq.tex).join(", \\quad "));
        }

        const appendAllScmDrawer = () => {
            const observedIds = state.nodes.filter(n => !latentSet.has(n.id)).map(n => n.id);
            if (observedIds.length < 2) return;
            const allDetails = html("details");
            allDetails.className = "dag-studio-scm-all";
            allDetails.open = scmAllOpen;
            listen(allDetails, "toggle", () => { scmAllOpen = allDetails.open; });
            allDetails.append(html("summary", "All structural equations (" + observedIds.length + ")"));
            const body = html("div");
            body.className = "dag-studio-scm-all-body";
            const list = html("div");
            list.className = "dag-studio-scm-list";
            const allEqs = observedIds.map(scmEqFor);
            for (const eq of allEqs) {
                const line = html("div");
                line.className = "dag-studio-math";
                const math = m("math", eq.mml);
                math.setAttribute("display", "inline");
                line.append(math);
                list.append(line);
            }
            const alignedTex = "\\begin{aligned}\n" +
                allEqs.map(eq => eq.tex.replace(" := ", " &:= ")).join(" \\\\\n") +
                "\n\\end{aligned}";
            const copyAll = button(body, "LaTeX", () => {
                if (!navigator.clipboard) return;
                navigator.clipboard.writeText(alignedTex).then(() => {
                    copyAll.textContent = "Copied";
                    setTimeout(() => { copyAll.textContent = "LaTeX"; }, 1200);
                });
            });
            copyAll.className = "dag-studio-copy-latex";
            copyAll.setAttribute("aria-label", "Copy all structural equations as LaTeX");
            body.prepend(list);
            allDetails.append(body);
            mathRow.append(allDetails);
        };

        if (!identification || identification.status !== "identified") {
            appendAllScmDrawer();
            return;
        }

        // 2 & 3. Expectation (measure-agnostic) and Distribution (Pearl P/∑) rows
        const {strategy, adjustment_sets, mediators} = identification;
        const x = state.query?.exposure?.[0] ? name(state.query.exposure[0]) : "X";
        const y = state.query?.outcome?.[0] ? name(state.query.outcome[0]) : "Y";
        const vars = (strategy === "frontdoor" ? mediators : adjustment_sets?.[0]) || [];
        const zNames = vars.map(name);
        const tx = texVar(x), ty = texVar(y), tz = zNames.map(texVar).join(", ");
        const lx = lowerVal(x), tlx = texLower(x);

        let expExpr, expTex, distExpr, distTex;
        if (strategy === "indirect_zero") {
            expExpr = mrow(m("mtext", "NIE"), paren(mi(x), mo("→"), mi(y)), mo("="), m("mn", "0"));
            expTex = "\\operatorname{NIE}(" + tx + " \\to " + ty + ") = 0";
            distExpr = mrow(m("mtext", "NIE"), paren(mi(x), mo("→"), mi(y)), mo("="), m("mn", "0"));
            distTex = expTex;
        } else if (strategy === "mediation_formula") {
            const mNames = (mediators || []).map(name);
            const wNames = (adjustment_sets?.[0] || []).map(name);
            const tm = mNames.map(texVar).join(", ");
            const tw = wNames.map(texVar).join(", ");
            const x0 = () => m("msub", mi(x), m("mn", "0"));
            const x1 = () => m("msub", mi(x), m("mn", "1"));
            const lx0 = () => m("msub", mi(lx), m("mn", "0"));
            const lx1 = () => m("msub", mi(lx), m("mn", "1"));
            const tx0 = tx + "_0", tx1 = tx + "_1";
            const tlx0 = tlx + "_0", tlx1 = tlx + "_1";
            // Expectation form
            const innerY = wNames.length
                ? expOp(null, mi(y), mo("|"), lx0(), mo(","), listRow(mNames), mo(","), listRow(wNames))
                : expOp(null, mi(y), mo("|"), lx0(), mo(","), listRow(mNames));
            const innerY2 = wNames.length
                ? expOp(null, mi(y), mo("|"), lx0(), mo(","), listRow(mNames), mo(","), listRow(wNames))
                : expOp(null, mi(y), mo("|"), lx0(), mo(","), listRow(mNames));
            const subM1 = wNames.length ? mrow(listRow(mNames), mo("|"), lx1(), mo(","), listRow(wNames)) : mrow(listRow(mNames), mo("|"), lx1());
            const subM0 = wNames.length ? mrow(listRow(mNames), mo("|"), lx0(), mo(","), listRow(wNames)) : mrow(listRow(mNames), mo("|"), lx0());
            const diffExp = mrow(expOp(subM1, innerY), mo("−"), expOp(subM0, innerY2));
            expExpr = mrow(
                m("mtext", "NIE"), paren(mi(x), mo("→"), mi(y)), mo("="),
                wNames.length ? expOp(listRow(wNames), diffExp) : diffExp,
            );
            expTex = wNames.length
                ? "\\operatorname{NIE}(" + tx + " \\to " + ty + ") = \\mathbb{E}_{" + tw + "}\\!\\left[\\mathbb{E}_{" + tm + " \\mid " + tlx1 + ", " + tw + "}[\\mathbb{E}[" + ty + " \\mid " + tlx0 + ", " + tm + ", " + tw + "]] - \\mathbb{E}_{" + tm + " \\mid " + tlx0 + ", " + tw + "}[\\mathbb{E}[" + ty + " \\mid " + tlx0 + ", " + tm + ", " + tw + "]]\\right]"
                : "\\operatorname{NIE}(" + tx + " \\to " + ty + ") = \\mathbb{E}_{" + tm + " \\mid " + tlx1 + "}[\\mathbb{E}[" + ty + " \\mid " + tlx0 + ", " + tm + "]] - \\mathbb{E}_{" + tm + " \\mid " + tlx0 + "}[\\mathbb{E}[" + ty + " \\mid " + tlx0 + ", " + tm + "]]";
            // Distributional form
            const yCond = wNames.length ? [x0(), mo(","), listRow(mNames), mo(","), listRow(wNames)] : [x0(), mo(","), listRow(mNames)];
            const mCond1 = wNames.length ? [x1(), mo(","), listRow(wNames)] : [x1()];
            const mCond0 = wNames.length ? [x0(), mo(","), listRow(wNames)] : [x0()];
            const diffProb = bracket(
                prob(listRow(mNames), mo("|"), ...mCond1),
                mo("−"),
                prob(listRow(mNames), mo("|"), ...mCond0),
            );
            const rhs = wNames.length
                ? mrow(sumOver(wNames), sumOver(mNames), prob(mi(y), mo("|"), ...yCond), diffProb, prob(listRow(wNames)))
                : mrow(sumOver(mNames), prob(mi(y), mo("|"), ...yCond), diffProb);
            distExpr = mrow(m("mtext", "NIE"), paren(mi(x), mo("→"), mi(y)), mo("="), rhs);
            distTex = wNames.length
                ? "\\operatorname{NIE}(" + tx + " \\to " + ty + ") = \\sum_{" + tw + "} \\sum_{" + tm + "} P(" + ty + " \\mid " + tx0 + ", " + tm + ", " + tw + ")\\,[P(" + tm + " \\mid " + tx1 + ", " + tw + ") - P(" + tm + " \\mid " + tx0 + ", " + tw + ")]\\, P(" + tw + ")"
                : "\\operatorname{NIE}(" + tx + " \\to " + ty + ") = \\sum_{" + tm + "} P(" + ty + " \\mid " + tx0 + ", " + tm + ")\\,[P(" + tm + " \\mid " + tx1 + ") - P(" + tm + " \\mid " + tx0 + ")]";
        } else if (strategy === "direct_zero") {
            expExpr = mrow(m("mtext", "CDE"), paren(mi(x), mo("→"), mi(y)), mo("="), m("mn", "0"));
            expTex = "\\operatorname{CDE}(" + tx + " \\to " + ty + ") = 0";
            distExpr = mrow(m("mtext", "CDE"), paren(mi(x), mo("→"), mi(y)), mo("="), m("mn", "0"));
            distTex = expTex;
        } else if (strategy === "direct_adjustment") {
            const mIds = mediators || [];
            const wIds = vars.filter(id => !mIds.includes(id));
            const mNames = mIds.map(name);
            const wNames = wIds.map(name);
            const doNames = [x, ...mNames];
            const doLow = [lx, ...mNames.map(lowerVal)];
            const condNames = [x, ...mNames, ...wNames];
            const condLow = [lx, ...mNames.map(lowerVal), ...wNames];
            const tDo = doNames.map(texVar).join(", ");
            const tDoLow = doLow.map(texVar).join(", ");
            const tCond = condNames.map(texVar).join(", ");
            const tCondLow = condLow.map(texVar).join(", ");
            const yDo = m("msup", mi(y), doOp(doLow));
            if (wNames.length) {
                const tw = wNames.map(texVar).join(", ");
                expExpr = mrow(expOp(null, yDo), mo("="), expOp(listRow(wNames), expOp(null, mi(y), mo("|"), listRow(condLow))));
                expTex = "\\mathbb{E}[" + ty + "^{\\operatorname{do}(" + tDoLow + ")}] = \\mathbb{E}_{" + tw + "}\\!\\left[\\mathbb{E}[" + ty + " \\mid " + tCondLow + "]\\right]";
                distExpr = mrow(
                    prob(mi(y), mo("|"), doOp(doNames)), mo("="),
                    sumOver(wNames), prob(mi(y), mo("|"), listRow(condNames)),
                    prob(listRow(wNames)),
                );
                distTex = "P(" + ty + " \\mid \\operatorname{do}(" + tDo + ")) = \\sum_{" + tw + "} P(" + ty +
                    " \\mid " + tCond + ")\\, P(" + tw + ")";
            } else {
                expExpr = mrow(expOp(null, yDo), mo("="), expOp(null, mi(y), mo("|"), listRow(condLow)));
                expTex = "\\mathbb{E}[" + ty + "^{\\operatorname{do}(" + tDoLow + ")}] = \\mathbb{E}[" + ty + " \\mid " + tCondLow + "]";
                distExpr = mrow(
                    prob(mi(y), mo("|"), doOp(doNames)), mo("="),
                    prob(mi(y), mo("|"), listRow(condNames)),
                );
                distTex = "P(" + ty + " \\mid \\operatorname{do}(" + tDo + ")) = P(" + ty + " \\mid " + tCond + ")";
            }
        } else if (strategy === "frontdoor") {
            const xp = () => m("msup", mi(x), mo("′"));
            const yDo = m("msup", mi(y), doOp(lx));
            expExpr = mrow(
                expOp(null, yDo), mo("="),
                expOp(mrow(listRow(zNames), mo("|"), mi(lx)), expOp(xp(), expOp(null, mi(y), mo("|"), xp(), mo(","), listRow(zNames)))),
            );
            expTex = "\\mathbb{E}[" + ty + "^{\\operatorname{do}(" + tlx + ")}] = \\mathbb{E}_{" + tz + " \\mid " + tlx + "}\\!\\left[\\mathbb{E}_{" + tx + "'}\\!\\left[\\mathbb{E}[" + ty + " \\mid " + tx + "', " + tz + "]\\right]\\right]";
            distExpr = mrow(
                prob(mi(y), mo("|"), doOp(x)), mo("="),
                sumOver(zNames), prob(listRow(zNames), mo("|"), mi(x)),
                sumOver([x + "′"]), prob(mi(y), mo("|"), xp(), mo(","), listRow(zNames)),
                prob(xp()),
            );
            distTex = "P(" + ty + " \\mid \\operatorname{do}(" + tx + ")) = \\sum_{" + tz + "} P(" + tz +
                " \\mid " + tx + ") \\sum_{" + tx + "'} P(" + ty + " \\mid " + tx + "', " + tz + ")\\, P(" + tx + "')";
        } else if (zNames.length) {
            const yDo = m("msup", mi(y), doOp(lx));
            expExpr = mrow(
                expOp(null, yDo), mo("="),
                expOp(listRow(zNames), expOp(null, mi(y), mo("|"), mi(lx), mo(","), listRow(zNames))),
            );
            expTex = "\\mathbb{E}[" + ty + "^{\\operatorname{do}(" + tlx + ")}] = \\mathbb{E}_{" + tz + "}\\!\\left[\\mathbb{E}[" + ty + " \\mid " + tlx + ", " + tz + "]\\right]";
            distExpr = mrow(
                prob(mi(y), mo("|"), doOp(x)), mo("="),
                sumOver(zNames), prob(mi(y), mo("|"), mi(x), mo(","), listRow(zNames)),
                prob(listRow(zNames)),
            );
            distTex = "P(" + ty + " \\mid \\operatorname{do}(" + tx + ")) = \\sum_{" + tz + "} P(" + ty +
                " \\mid " + tx + ", " + tz + ")\\, P(" + tz + ")";
        } else {
            const yDo = m("msup", mi(y), doOp(lx));
            expExpr = mrow(expOp(null, yDo), mo("="), expOp(null, mi(y), mo("|"), mi(lx)));
            expTex = "\\mathbb{E}[" + ty + "^{\\operatorname{do}(" + tlx + ")}] = \\mathbb{E}[" + ty + " \\mid " + tlx + "]";
            distExpr = mrow(prob(mi(y), mo("|"), doOp(x)), mo("="), prob(mi(y), mo("|"), mi(x)));
            distTex = "P(" + ty + " \\mid \\operatorname{do}(" + tx + ")) = P(" + ty + " \\mid " + tx + ")";
        }
        addMathItem("Expectation", expExpr, expTex);
        addMathItem("Distribution", distExpr, distTex);
        appendAllScmDrawer();
    }

    function describe(identification) {
        if (!identification) return "";
        const {status,strategy,diagnostics,adjustment_sets,mediators} = identification;
        const name = id => state.nodes.find(node => node.id === id)?.label || id;
        if (status === "identified") {
            const x = state.query?.exposure?.[0] ? name(state.query.exposure[0]) : "exposure";
            const y = state.query?.outcome?.[0] ? name(state.query.outcome[0]) : "outcome";
            const variables = strategy === "frontdoor" ? mediators : adjustment_sets[0];
            const setText = variables?.length ? "{" + variables.map(name).join(", ") + "}" : "∅";
            let headline;
            if (strategy === "indirect_zero") {
                headline = "Natural indirect effect of " + x + " on " + y + " is zero (no directed indirect path from " + x + " to " + y + ").";
            } else if (strategy === "mediation_formula") {
                const medList = (mediators || []).map(name).join(", ");
                const medText = "{" + medList + "}";
                headline = variables?.length
                    ? "Natural indirect effect of " + x + " on " + y + " through " + medText + " is identifiable via Pearl's mediation formula; adjustment set: " + setText + "."
                    : "Natural indirect effect of " + x + " on " + y + " through " + medText + " is identifiable via Pearl's mediation formula with no covariate adjustment needed.";
            } else if (strategy === "direct_zero") {
                headline = "Controlled direct effect of " + x + " on " + y + " is zero (no direct edge " + x + " → " + y + ").";
            } else if (strategy === "direct_adjustment") {
                headline = variables?.length
                    ? "Controlled direct effect of " + x + " on " + y + " is identifiable by adjustment; minimal adjustment set: " + setText + "."
                    : "Controlled direct effect of " + x + " on " + y + " is identifiable with no adjustment needed (∅ blocks all non-direct paths).";
            } else if (strategy === "frontdoor") {
                headline = "Total effect of " + x + " on " + y + " is identifiable via the frontdoor criterion through " + setText + ".";
            } else if (strategy === "backdoor") {
                headline = variables?.length
                    ? "Total effect of " + x + " on " + y + " is identifiable via the backdoor criterion; minimal adjustment set: " + setText + "."
                    : "Total effect of " + x + " on " + y + " is identifiable with no adjustment needed (∅ satisfies the backdoor criterion).";
            } else {
                headline = "Total effect of " + x + " on " + y + " is identifiable by covariate adjustment for " + setText + ".";
            }
            return [headline,...diagnostics].join(" ");
        }
        return diagnostics.join(" ");
    }
    const edgeKey = (src,dst,type) => JSON.stringify(
        type === "Bidirected" && dst < src ? [dst,src,type] : [src,dst,type]
    );
    function highlight(identification) {
        const highlighted = new Map();
        const paths = identification?.paths || {};
        for (const [kind, style] of [["blocked","blocked"],["biasing","open"],["causal","causal"]]) {
            for (const [src,dst,type] of paths[kind] || []) {
                highlighted.set(edgeKey(src,dst,type), style);
            }
        }
        if (!paths.causal && !paths.biasing) {
            for (const [src,dst,type] of paths.open || []) {
                highlighted.set(edgeKey(src,dst,type), "open");
            }
        }
        for (const [edge,path] of edgeElements) {
            const colour = highlighted.get(edgeKey(edge.src,edge.dst,edge.type)) || "regular";
            path.classList.toggle("causal",colour === "causal");
            path.classList.toggle("open",colour === "open");
            path.classList.toggle("blocked",colour === "blocked");
            const marker = "url(#" + prefix + "-" + colour + ")";
            path.setAttribute("marker-end",marker);
            if (edge.type === "Bidirected") path.setAttribute("marker-start",marker);
        }
    }

    function sameEdge(first,second) {
        return first && second && first.src === second.src && first.dst === second.dst
            && first.type === second.type && first.lag === second.lag;
    }
    function placeLabel(id, text) {
        const pos = points.get(id);
        const angles = [];
        const normAngle = a => ((a % (2 * Math.PI)) + 2 * Math.PI) % (2 * Math.PI);
        for (const [edge] of edgeElements) {
            if (edge.src !== id && edge.dst !== id) continue;
            if (edge.src === edge.dst) {
                // Self-loop arcs upward (-π/2 in SVG y-down coords)
                angles.push(normAngle(-Math.PI / 2 - 0.55), normAngle(-Math.PI / 2 + 0.55));
                continue;
            }
            const a = points.get(edge.src), b = points.get(edge.dst);
            const dx = b.x - a.x, dy = b.y - a.y;
            const length = Math.hypot(dx, dy) || 1;
            const ux = dx / length, uy = dy / length;
            const hasReverse = edge.type === "Directed" &&
                state.edges.some(other => other !== edge && other.type === "Directed" &&
                    other.src === edge.dst && other.dst === edge.src);
            const bow = edge.type === "Bidirected" ? Math.max(radius, length / 6) :
                hasReverse ? Math.max(radius * 1.2, length / 5.5) : 0;
            if (bow !== 0) {
                const cx = (a.x + b.x) / 2 - uy * bow, cy = (a.y + b.y) / 2 + ux * bow;
                angles.push(normAngle(Math.atan2(cy - pos.y, cx - pos.x)));
            } else {
                const other = edge.src === id ? b : a;
                angles.push(normAngle(Math.atan2(other.y - pos.y, other.x - pos.x)));
            }
        }
        let theta = Math.PI / 2; // default below node when isolated
        if (angles.length === 1) {
            theta = normAngle(angles[0] + Math.PI);
        } else if (angles.length > 1) {
            angles.sort((a, b) => a - b);
            let bestGap = -1;
            for (let i = 0; i < angles.length; i++) {
                const next = i + 1 < angles.length ? angles[i + 1] : angles[0] + 2 * Math.PI;
                const gap = next - angles[i];
                const mid = normAngle(angles[i] + gap / 2);
                // Prefer below/above slightly on near-ties (e.g. horizontal chain A -> B -> C)
                const score = gap + 0.02 * Math.abs(Math.sin(mid));
                if (score > bestGap) {
                    bestGap = score;
                    theta = mid;
                }
            }
        }
        const cos = Math.cos(theta), sin = Math.sin(theta);
        const dist = radius * 1.48;
        const anchor = cos > 0.35 ? "start" : cos < -0.35 ? "end" : "middle";
        const baseline = sin > 0.35 ? "hanging" : sin < -0.35 ? "auto" : "central";
        const observed = observationStyle(id);
        const compact = observed && canvas.clientWidth < 550;
        const fontSize = radius * (compact ? 1.3 : 0.92);
        const x = cos * dist;
        let y = sin * dist;
        if (observed) {
            const {display} = nodeElements.get(id);
            const lines = [""];
            for (const word of display.split(/\s+/)) {
                const end = lines.length - 1;
                if (compact && lines[end] && lines[end].length + word.length > 18) lines.push(word);
                else lines[end] += lines[end] ? " " + word : word;
            }
            text.replaceChildren(...lines.map((line, i) => {
                const part = svg("tspan", {x, dy: i === 0 ? "0" : "1.15em"});
                part.textContent = i + 1 === lines.length ? line : line + " ";
                return part;
            }));
            if (sin < -0.35) y -= (lines.length - 1) * fontSize * 1.15;
        }
        set(text, {
            x, y,
            "text-anchor": anchor,
            "dominant-baseline": baseline,
            "font-size": fontSize,
        });
    }
    function draw(movedID) {
        const labelTargets = movedID ? new Set([movedID]) : null;
        for (const [id,{group,circle}] of nodeElements) {
            if (movedID && id !== movedID) continue;
            const {x,y} = points.get(id);
            group.setAttribute("transform",`translate(${x} ${y})`);
            circle.setAttribute("r",radius);
        }
        for (const [edge,path,hit,cut] of edgeElements) {
            if (movedID && movedID !== edge.src && movedID !== edge.dst) continue;
            if (labelTargets) {
                labelTargets.add(edge.src);
                labelTargets.add(edge.dst);
            }
            const a = points.get(edge.src), b = points.get(edge.dst);
            const dx = b.x-a.x, dy = b.y-a.y;
            const length = Math.hypot(dx,dy) || 1;
            const ux = dx/length, uy = dy/length;
            const hasReverse = edge.type === "Directed" && edge.src !== edge.dst &&
                state.edges.some(other => other !== edge && other.type === "Directed" &&
                    other.src === edge.dst && other.dst === edge.src);
            const bow = edge.type === "Bidirected" ? Math.max(radius, length/6) :
                hasReverse ? Math.max(radius * 1.2, length/5.5) : 0;
            let d, mx, my;
            if (edge.src === edge.dst) {
                d = `M ${a.x-radius/2} ${a.y-radius/2} c ${-radius*2} ${-radius*3} ${radius*3} ${-radius*3} ${radius} 0`;
                mx = a.x;
                my = a.y - radius * 2.75;
            } else if (bow !== 0) {
                const cx = (a.x + b.x)/2 - uy*bow, cy = (a.y + b.y)/2 + ux*bow;
                const sdx = cx - a.x, sdy = cy - a.y, sl = Math.hypot(sdx, sdy) || 1;
                const edx = cx - b.x, edy = cy - b.y, el = Math.hypot(edx, edy) || 1;
                const x1 = a.x + (sdx/sl)*radius, y1 = a.y + (sdy/sl)*radius;
                const x2 = b.x + (edx/el)*radius, y2 = b.y + (edy/el)*radius;
                d = `M ${x1} ${y1} Q ${cx} ${cy} ${x2} ${y2}`;
                mx = 0.25 * x1 + 0.5 * cx + 0.25 * x2;
                my = 0.25 * y1 + 0.5 * cy + 0.25 * y2;
            } else {
                const x1 = a.x + ux*radius, y1 = a.y + uy*radius;
                const x2 = b.x - ux*radius, y2 = b.y - uy*radius;
                d = `M ${x1} ${y1} L ${x2} ${y2}`;
                mx = (x1 + x2) / 2;
                my = (y1 + y2) / 2;
            }
            path.setAttribute("d",d);
            if (hit) hit.setAttribute("d",d);
            if (cut) {
                const cs = radius * 0.45;
                cut.setAttribute("d", `M ${mx - cs} ${my - cs} L ${mx + cs} ${my + cs} M ${mx - cs} ${my + cs} L ${mx + cs} ${my - cs}`);
            }
        }
        for (const [id,{text}] of nodeElements) {
            if (labelTargets && !labelTargets.has(id)) continue;
            placeLabel(id, text);
        }
    }
    function updateControls() {
        for (const [id,{group}] of nodeElements) group.classList.toggle("selected",id === selectedNode);
        for (const [edge,path] of edgeElements) path.classList.toggle("selected",sameEdge(selectedEdge,edge));
        label.disabled = !selectedNode;
        label.value = state.nodes.find(n=>n.id === selectedNode)?.label || "";
        for (const [role,control] of Object.entries(roleButtons)) {
            control.disabled = !selectedNode;
            control.setAttribute("aria-pressed",state.query[role].includes(selectedNode));
        }
        remove.disabled = !selectedNode && !selectedEdge;
        estimand.value = state.query.estimand || "total";
        undo.disabled = !state.undo;
        redo.disabled = !state.redo;
    }
    function updateCode() {
        if (!state || dirty) return;
        const output = codeType.value === "Julia" ? state.julia : state.dagitty;
        if (!output) return;
        code.value = output.text;
        codeStatus.textContent = output.error || "";
    }
    function select(id) {
        selectedNode = id;
        selectedEdge = null;
        updateControls();
        if (state) renderMath(state.identification);
    }
    function send(op, fields={}) {
        if (!state || pending) return;
        const request = ++sequence;
        if (op === "preview_edge") latestPreview = request;
        else {
            pending = {request,op,fields};
            host.setAttribute("aria-busy","true");
            latestPreview = 0;
        }
        commands.notify(JSON.stringify({version:1,request,revision:state.revision,op,...fields}));
    }
    function triggerDownload(blob, filename) {
        const isMobile = typeof navigator !== "undefined" &&
            /Mobi|Android|iPhone|iPad/i.test(navigator.userAgent || "");
        if (isMobile && typeof File === "function" && typeof navigator.share === "function") {
            try {
                const file = new File([blob], filename, {type: blob.type || "application/octet-stream"});
                if (typeof navigator.canShare === "function" && navigator.canShare({files: [file]})) {
                    navigator.share({files: [file], title: filename}).catch(() => {});
                    return;
                }
            } catch (_) {
                // Fall through to anchor download
            }
        }
        const url = URL.createObjectURL(blob);
        const link = html("a");
        link.href = url;
        link.download = filename;
        link.rel = "noopener";
        link.style.display = "none";
        document.body.appendChild(link);
        link.click();
        link.remove();
        setTimeout(() => URL.revokeObjectURL(url), 30000);
    }
    function exportPng() {
        const rect = canvas.getBoundingClientRect();
        const baseW = rect.width > 0 ? rect.width : 800;
        const baseH = rect.height > 0 ? rect.height : Math.round(baseW * (viewBox.h / (viewBox.w || 1)));
        const scale = 2;
        const outW = Math.max(1, Math.round(baseW * scale));
        const outH = Math.max(1, Math.round(baseH * scale));
        const clone = canvas.cloneNode(true);
        const srcEls = canvas.querySelectorAll("*");
        const dstEls = clone.querySelectorAll("*");
        for (let i = 0; i < srcEls.length && i < dstEls.length; i++) {
            const srcEl = srcEls[i];
            const dstEl = dstEls[i];
            const tag = srcEl.tagName.toLowerCase();
            const cs = getComputedStyle(srcEl);
            if (tag === "circle" || tag === "path" || tag === "line") {
                dstEl.style.fill = cs.fill;
                dstEl.style.stroke = cs.stroke;
                const nonScaling = srcEl.getAttribute("vector-effect") === "non-scaling-stroke";
                const sw = parseFloat(cs.strokeWidth);
                if (Number.isFinite(sw)) {
                    dstEl.style.strokeWidth = (nonScaling ? sw * scale : sw) + "px";
                }
                if (cs.strokeDasharray && cs.strokeDasharray !== "none") {
                    dstEl.style.strokeDasharray = nonScaling
                        ? cs.strokeDasharray.replace(/[\d.]+/g, n => String(parseFloat(n) * scale))
                        : cs.strokeDasharray;
                }
                dstEl.style.opacity = cs.opacity;
                dstEl.style.visibility = cs.visibility;
            } else if (tag === "text" || tag === "tspan") {
                dstEl.style.fill = cs.fill;
                dstEl.style.fontFamily = cs.fontFamily;
                dstEl.style.fontWeight = cs.fontWeight;
                dstEl.style.opacity = cs.opacity;
            }
        }
        clone.setAttribute("xmlns", ns);
        clone.setAttribute("width", String(outW));
        clone.setAttribute("height", String(outH));
        const fitScale = Math.min(baseW / viewBox.w, baseH / viewBox.h);
        const visW = fitScale > 0 ? baseW / fitScale : viewBox.w;
        const visH = fitScale > 0 ? baseH / fitScale : viewBox.h;
        const visX = viewBox.x + (viewBox.w - visW) / 2;
        const visY = viewBox.y + (viewBox.h - visH) / 2;
        const bg = svg("rect", {x: visX, y: visY, width: visW, height: visH, fill: "#ffffff"});
        clone.prepend(bg);
        const serialized = new XMLSerializer().serializeToString(clone);
        const svgBlob = new Blob([serialized], {type: "image/svg+xml;charset=utf-8"});
        const svgUrl = URL.createObjectURL(svgBlob);
        const img = new Image();
        img.onload = () => {
            try {
                const offscreen = document.createElement("canvas");
                offscreen.width = outW;
                offscreen.height = outH;
                const ctx = offscreen.getContext("2d");
                if (ctx) {
                    ctx.fillStyle = "#ffffff";
                    ctx.fillRect(0, 0, outW, outH);
                    ctx.drawImage(img, 0, 0, outW, outH);
                    offscreen.toBlob(pngBlob => {
                        if (pngBlob) triggerDownload(pngBlob, "dag.png");
                    }, "image/png");
                }
            } finally {
                URL.revokeObjectURL(svgUrl);
            }
        };
        img.onerror = () => {
            URL.revokeObjectURL(svgUrl);
        };
        img.src = svgUrl;
    }
    function receive(raw) {
        if (!host.isConnected) return false;
        const message = JSON.parse(raw);
        if (pending && pending.request === message.request) {
            if (!message.error && pending.op.startsWith("import_")) dirty = false;
            if (!message.error && pending.op === "rename_node" && selectedNode === pending.fields.id) {
                selectedNode = String(pending.fields.label || "").trim();
            }
            pending = null;
            host.setAttribute("aria-busy","false");
        }
        const incoming = message.snapshot;
        if (incoming) {
            const refit = !state || state.nodes.length === 0 || message.imported;
            const clearedVisits = visitStyles.size > 0 &&
                (message.imported || incoming.semantic_revision !== state.semantic_revision);
            if (clearedVisits) visitStyles.clear();
            if (message.imported) observation = null;
            if (observation) {
                const currentIDs = new Set(incoming.nodes.map(node => node.id));
                for (const id of Object.keys(observation)) {
                    if (!currentIDs.has(id)) delete observation[id];
                }
            }
            state = incoming;
            if (refit || clearedVisits) fit();
            render();
            if (refit || clearedVisits) fitObservationLabels();
        }
        if (message.request === latestPreview && latestPreview) {
            previewStatus.textContent = message.error || describe(message.preview);
            if (message.preview) highlight(message.preview);
        } else if (message.error && incoming) status.textContent = message.error;
        if (message.download) {
            const {format,data} = message.download;
            const bytes = Uint8Array.from(atob(data),c=>c.charCodeAt(0));
            const blob = new Blob([bytes],{type:format === "svg" ? "image/svg+xml" : "application/pdf"});
            triggerDownload(blob, "dag." + format);
        }
        return true;
    }
    const point = event => {
        const ctm = canvas.getScreenCTM();
        return ctm ? new DOMPoint(event.clientX,event.clientY).matrixTransform(ctm.inverse()) : null;
    };
    function hitNode(event, touchRadiusPx = 18) {
        if (typeof document.elementsFromPoint === "function") {
            for (const el of document.elementsFromPoint(event.clientX,event.clientY)) {
                const nodeEl = el.closest?.("[data-node]");
                if (nodeEl && canvas.contains(nodeEl)) return nodeEl.dataset.node;
            }
        } else {
            const nodeEl = document.elementFromPoint?.(event.clientX,event.clientY)?.closest?.("[data-node]");
            if (nodeEl && canvas.contains(nodeEl)) return nodeEl.dataset.node;
        }
        const p = point(event);
        if (!p || !points.size) return undefined;
        const scale = svgScale();
        const hitRadius = event.pointerType === "touch" && scale > 0
            ? Math.max(radius * 1.35, touchRadiusPx / scale)
            : radius;
        let bestId;
        let bestDist = hitRadius;
        for (const [id, pos] of points) {
            const dist = Math.hypot(p.x - pos.x, p.y - pos.y);
            if (dist <= bestDist) {
                bestDist = dist;
                bestId = id;
            }
        }
        return bestId;
    }
    function hitEdge(event) {
        if (typeof document.elementsFromPoint === "function") {
            for (const el of document.elementsFromPoint(event.clientX,event.clientY)) {
                if (canvas.contains(el) && (el.classList?.contains("dag-studio-link") || el.classList?.contains("dag-studio-hit"))) {
                    return true;
                }
            }
            return false;
        }
        const el = document.elementFromPoint?.(event.clientX,event.clientY);
        return Boolean(el && canvas.contains(el) &&
            (el.classList?.contains("dag-studio-link") || el.classList?.contains("dag-studio-hit")));
    }
    function addNodeAt(p) {
        if (!state || pending || !p) return;
        const used = new Set(state.nodes.map(n => n.id));
        let k = state.nodes.length + 1;
        while (used.has("n" + k)) k++;
        const newID = "n" + k;
        mode = null;
        add.setAttribute("aria-pressed","false");
        send("add_node",{id:newID,label:"Node " + k,position:[p.x,-p.y]});
    }
    function startPinch() {
        if (touches.size < 2) return;
        const [first, second] = touches.values();
        const dist = Math.hypot(second.x - first.x, second.y - first.y);
        pinch = {
            dist: Math.max(dist, 1),
            midX: (first.x + second.x) / 2,
            midY: (first.y + second.y) / 2,
        };
    }
    function tapSlop(event) {
        return event && event.pointerType === "touch" ? 14 : 4;
    }
    function endPan(cancel, event = null) {
        if (!pan) return;
        const slop = tapSlop(event);
        const wasMoved = pan.moved || Boolean(event && Math.hypot(event.clientX - pan.startX, event.clientY - pan.startY) > slop);
        if (!cancel && !wasMoved) {
            select(null);
            if (event && event.pointerType === "touch") {
                const now = performance.now();
                if (lastCanvasTap &&
                    now - lastCanvasTap.time <= 420 &&
                    Math.hypot(event.clientX - lastCanvasTap.x, event.clientY - lastCanvasTap.y) <= 48) {
                    lastCanvasTap = null;
                    lastTouchAddAt = now;
                    const p = point(event);
                    if (p) addNodeAt(p);
                } else {
                    lastCanvasTap = {time: now, x: event.clientX, y: event.clientY};
                }
            }
        } else {
            lastCanvasTap = null;
        }
        pan = null;
        canvas.classList.remove("panning");
    }
    listen(canvas, "wheel", event => {
        event.preventDefault();
        if (!state) return;
        const delta = event.deltaMode === 1 ? event.deltaY * 16 :
            event.deltaMode === 2 ? event.deltaY * 400 : event.deltaY;
        if (!delta) return;
        const factor = Math.min(1.35, Math.max(0.75, Math.exp(delta * (event.ctrlKey ? 0.01 : 0.0025))));
        zoomBy(factor, event.clientX, event.clientY);
    }, {passive:false});
    listen(canvas, "dblclick", event => {
        if (!state || pending) return;
        if (performance.now() - lastTouchAddAt < 500) return;
        if (hitNode(event) || hitEdge(event)) return;
        lastCanvasTap = null;
        addNodeAt(point(event));
    });
    listen(canvas,"pointerdown",event => {
        if (event.pointerType === "touch") touches.set(event.pointerId, {x:event.clientX, y:event.clientY});
    }, {capture:true});
    listen(canvas,"pointerdown",event => {
        if (!state) return;
        if (event.pointerType === "touch" && touches.size >= 2) {
            if (drag) release(event, true);
            lastCanvasTap = null;
            endPan(true);
            startPinch();
            canvas.setPointerCapture(event.pointerId);
            event.preventDefault();
            return;
        }
        if (pending || (event.pointerType === "mouse" && event.button !== 0)) return;
        const id = hitNode(event, 26);
        if (!id && mode === "add") {
            lastCanvasTap = null;
            addNodeAt(point(event));
            return;
        }
        if (!id) {
            pan = {
                pointerId: event.pointerId,
                startX: event.clientX,
                startY: event.clientY,
                startViewBox: {...viewBox},
                moved: false,
            };
            canvas.setPointerCapture(event.pointerId);
            event.preventDefault();
            return;
        }
        lastCanvasTap = null;
        drag = {
            id,
            pointerId:event.pointerId,
            edge:event.shiftKey || selectedNode !== id,
            startX:event.clientX,
            startY:event.clientY,
            moved:false,
        };
        canvas.setPointerCapture(event.pointerId);
        event.preventDefault();
    });
    listen(canvas,"pointermove",event => {
        if (event.pointerType === "touch" && touches.has(event.pointerId)) {
            touches.set(event.pointerId, {x:event.clientX, y:event.clientY});
            if (pinch && touches.size >= 2) {
                const [first, second] = touches.values();
                const newDist = Math.hypot(second.x - first.x, second.y - first.y);
                const newMidX = (first.x + second.x) / 2;
                const newMidY = (first.y + second.y) / 2;
                panBy(newMidX - pinch.midX, newMidY - pinch.midY);
                if (pinch.dist > 1 && newDist > 1) {
                    zoomBy(pinch.dist / newDist, newMidX, newMidY);
                }
                pinch.dist = Math.max(newDist, 1);
                pinch.midX = newMidX;
                pinch.midY = newMidY;
                return;
            }
        }
        if (pan && event.pointerId === pan.pointerId) {
            const dx = event.clientX - pan.startX;
            const dy = event.clientY - pan.startY;
            if (!pan.moved && Math.hypot(dx, dy) <= tapSlop(event)) return;
            if (!pan.moved) {
                pan.moved = true;
                canvas.classList.add("panning");
            }
            panBy(dx, dy, pan.startViewBox);
            return;
        }
        if (!drag || event.pointerId !== drag.pointerId) return;
        if (!drag.moved && Math.hypot(event.clientX-drag.startX,event.clientY-drag.startY) <= tapSlop(event)) return;
        drag.moved = true;
        const p = point(event);
        if (!p) return;
        if (drag.edge) {
            const a = points.get(drag.id);
            set(ghost,{visibility:"visible",x1:a.x,y1:a.y,x2:p.x,y2:p.y});
            const dst = hitNode(event, 26);
            if (dst !== hovered) {
                hovered = dst;
                previewStatus.textContent = "";
                latestPreview = 0;
                highlight(state.identification);
                if (dst && dst !== drag.id) send("preview_edge",{src:drag.id,dst,...edgeParams()});
            }
        } else {
            points.set(drag.id,p);
            if (!frame) {
                const id = drag.id;
                frame = requestAnimationFrame(() => { frame=0; draw(id); });
            }
        }
    });
    function release(event,cancel) {
        if (!drag) return;
        if (!cancel && !drag.moved) {
            select(drag.id);
        } else if (!cancel && drag.moved) {
            if (drag.edge) {
                const dst = hitNode(event, 26);
                if (dst && dst !== drag.id) send("add_edge",{src:drag.id,dst,...edgeParams()});
            } else {
                const p = point(event);
                if (p) send("move_node",{id:drag.id,position:[p.x,-p.y]});
            }
        } else if (cancel && drag.moved && !drag.edge) {
            const node = state.nodes.find(n=>n.id===drag.id);
            if (node) points.set(drag.id,{x:node.position[0],y:-node.position[1]});
            draw();
        }
        drag = null;
        hovered = null;
        latestPreview = 0;
        ghost.setAttribute("visibility","hidden");
        highlight(state.identification);
        previewStatus.textContent = "";
    }
    function finishPointer(event,cancel) {
        if (event.pointerType === "touch") {
            touches.delete(event.pointerId);
            if (touches.size < 2) pinch = null;
        }
        if (pan && event.pointerId === pan.pointerId) {
            endPan(cancel, event);
            return;
        }
        if (drag && event.pointerId === drag.pointerId) release(event,cancel);
    }
    listen(canvas,"pointerup",event => finishPointer(event,false));
    listen(canvas,"pointercancel",event => finishPointer(event,true));
    const workbench = host.closest(".dag-workbench-layout");
    if (workbench && observationPalette) {
        listen(workbench, "cw-observation-selection", event => {
            if (!state || event.target.closest(".dag-workbench-layout") !== workbench) return;
            const selection = event.detail;
            if (!Array.isArray(selection?.visits)) return;
            if (selection.visits.length && selection.semantic_revision != null &&
                selection.semantic_revision !== state.semantic_revision) return;
            visitStyles = observationVisitStyles(state.nodes, selection.visits, observationPalette);
            fit();
            render();
            fitObservationLabels();
        });
    }
    listen(window,"resize",() => {
        if (state && hasObservation() && !drag && !pan && !pinch) {
            fit();
            draw();
            fitObservationLabels();
        }
    });
    function dispose() {
        controller.abort();
        if (frame) cancelAnimationFrame(frame);
    }
    listen(window,"pagehide",dispose);
    responses.on(receive);
    receive(responses.value);
}
