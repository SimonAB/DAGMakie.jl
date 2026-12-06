/* SPDX-License-Identifier: MIT
 *
 * Pure helpers for Studio rolled-SCM MathML / LaTeX (issue #6).
 * Loaded before studio.js; also runnable under Node for regression tests.
 */
(function (root) {
    "use strict";

    /**
     * Whether a node should carry a time subscript in rolled SCM display.
     * @param {string|null|undefined} support - node metadata.temporal_support (stringified)
     * @param {boolean} hasLagGraph - true if any directed edge has lag > 0
     */
    function timeIndexesNode(support, hasLagGraph) {
        const raw = String(support == null ? "" : support).trim().toLowerCase();
        if (!raw) {
            return !!hasLagGraph;
        }
        if (raw === "global" || raw === "from_onset" || raw.startsWith("fromonsetsupport")) {
            return false;
        }
        if (raw === "pointwise") {
            return true;
        }
        return !!hasLagGraph;
    }

    /**
     * Format a variable for LaTeX copy.
     * @param {string} label
     * @param {number} lag - edge lag for parents; 0 for contemporaneous / LHS
     * @param {boolean} timeIndexed
     * @param {(s: string) => string} texVar
     */
    function formatVarTex(label, lag, timeIndexed, texVar) {
        const tv = texVar(label);
        if (!timeIndexed) {
            return tv;
        }
        return lag && lag > 0 ? tv + "_{t-" + lag + "}" : tv + "_{t}";
    }

    /**
     * Format a disturbance term for LaTeX copy.
     */
    function formatDisturbanceTex(label, timeIndexed, texVar) {
        const tv = texVar(label);
        return timeIndexed ? "U_{" + tv + ",t}" : "U_{" + tv + "}";
    }

    root.DAGMakieScmNotation = {
        timeIndexesNode: timeIndexesNode,
        formatVarTex: formatVarTex,
        formatDisturbanceTex: formatDisturbanceTex,
    };

    if (typeof module !== "undefined" && module.exports) {
        module.exports = root.DAGMakieScmNotation;
    }
})(typeof globalThis !== "undefined" ? globalThis : this);
