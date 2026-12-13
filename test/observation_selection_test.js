/* SPDX-License-Identifier: MIT */
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const studio = fs.readFileSync(path.join(__dirname, "../assets/studio/studio.js"), "utf8");
const getStyles = vm.runInNewContext(studio + "\nobservationVisitStyles");
const palette = JSON.parse(fs.readFileSync(0, "utf8"));
const nodes = ["Y", "X", "Y[2]", "X[2]", "R[2]", "S[2]"].map(id => ({id}));
const visits = [
    {time: 0, outcome_node: "Y", auxiliary_node: "X", status: "structural", selected: true, eligible: true},
    {time: 1, outcome_node: "Y", auxiliary_node: "X", status: "missing", selected: true, eligible: false},
    {time: 2, outcome_node: "Y[2]", auxiliary_node: "X[2]", recording_node: "R[2]",
        record_node: "S[2]", status: "observed", returned: true},
    {time: 3, outcome_node: "not in graph", status: "recorded"},
];
const before = JSON.stringify({nodes, visits});
const styles = getStyles(nodes, visits, palette);
assert.equal(styles.size, 6);
assert.equal(styles.get("Y").color, palette.roles.outcome.color);
assert.equal(styles.get("Y").strokecolor, palette.roles.outcome.strokecolor);
assert.equal(styles.get("Y").suffix, " · ref. [t=0 ◆ ✓] [t=1 × ⊘]");
assert.match(styles.get("Y").details.join(" "), /reference record missing/);
assert.match(styles.get("Y").details.join(" "), /ineligible for an observed contribution/);
assert.equal(styles.get("X").suffix, " · [t=0] [t=1]");
assert.equal(styles.get("S[2]").suffix, " ●");
assert.match(styles.get("S[2]").details.join(" "), /recording resumed/);
assert.equal(styles.get("Y[2]").suffix, "");
assert.equal(styles.get("R[2]").color, palette.roles.recording.color);
assert.equal(getStyles(nodes, [], palette).size, 0);
assert.equal(JSON.stringify({nodes, visits}), before);
console.log("observation_selection_test.js: ok");
