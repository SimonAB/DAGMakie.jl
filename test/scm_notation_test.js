/* SPDX-License-Identifier: MIT
 * Node regression for assets/studio/scm_notation.js (DAGMakie issue #6).
 */
"use strict";

const path = require("path");
const notation = require(path.join(__dirname, "..", "assets", "studio", "scm_notation.js"));

function assert(cond, msg) {
    if (!cond) {
        console.error("FAIL:", msg);
        process.exit(1);
    }
}

const texVar = (s) => (s.length === 1 ? s : "\\text{" + s + "}");

assert(notation.timeIndexesNode("global", true) === false, "global never time-indexed");
assert(notation.timeIndexesNode("from_onset", true) === false, "from_onset never time-indexed");
assert(notation.timeIndexesNode("FromOnsetSupport(2)", true) === false, "FromOnsetSupport string");
assert(notation.timeIndexesNode("pointwise", true) === true, "pointwise time-indexed when graph has lag");
assert(notation.timeIndexesNode("pointwise", false) === true, "pointwise still timed (explicit support)");
assert(notation.timeIndexesNode("", true) === true, "unspecified falls back to hasLag");
assert(notation.timeIndexesNode("", false) === false, "unspecified with no lag");
assert(notation.timeIndexesNode(null, true) === true, "null support falls back to hasLag");

assert(
    notation.formatVarTex("Assignment", 0, false, texVar) === "\\text{Assignment}",
    "global LHS unsuffixed",
);
assert(
    notation.formatVarTex("State", 0, true, texVar) === "\\text{State}_{t}",
    "pointwise LHS _t",
);
assert(
    notation.formatVarTex("State", 1, true, texVar) === "\\text{State}_{t-1}",
    "pointwise parent lag",
);
assert(
    notation.formatVarTex("Assignment", 1, false, texVar) === "\\text{Assignment}",
    "global parent ignores lag",
);
assert(
    notation.formatDisturbanceTex("State", true, texVar) === "U_{\\text{State},t}",
    "pointwise disturbance",
);
assert(
    notation.formatDisturbanceTex("Assignment", false, texVar) === "U_{\\text{Assignment}}",
    "global disturbance",
);

// Mixed-graph equation shape from issue #6:
// X_t := f_X(A, X_{t-1}, U_{X,t})
const a = notation.formatVarTex("A", 0, false, texVar);
const xLag = notation.formatVarTex("X", 1, true, texVar);
const xLhs = notation.formatVarTex("X", 0, true, texVar);
const u = notation.formatDisturbanceTex("X", true, texVar);
const eq = xLhs + " := f_{X}(" + [a, xLag, u].join(", ") + ")";
assert(
    eq === "X_{t} := f_{X}(A, X_{t-1}, U_{X,t})",
    "issue #6 expected equation, got: " + eq,
);

console.log("scm_notation_test.js: ok");
