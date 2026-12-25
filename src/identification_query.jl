# SPDX-License-Identifier: MIT

const DAGPathEdge = Tuple{NodeID, NodeID, EdgeType}

function _query_result(;
    status = :unsupported,
    identification_status = :unsupported_model_class,
    strategy = :none,
    adjustment_sets = Vector{NodeID}[],
    mediators = NodeID[],
    instruments = NodeID[],
    open_paths = Vector{NodeID}[],
    blocked_paths = Vector{NodeID}[],
    open_edges = DAGPathEdge[],
    causal_edges = DAGPathEdge[],
    biasing_edges = DAGPathEdge[],
    blocked_edges = DAGPathEdge[],
    diagnostics = String[],
    d_separated = nothing,
    certificate = nothing,
)
    return (;
        status, identification_status, strategy, adjustment_sets, mediators,
        instruments, open_paths, blocked_paths, open_edges, causal_edges,
        biasing_edges, blocked_edges, diagnostics, d_separated, certificate,
    )
end

_unsupported_query(message) = _query_result(diagnostics = [message])

"""
    evaluate_query(state::DAGState)

Evaluate a single-exposure, single-outcome total effect (`estimand = :total`),
controlled direct effect (`estimand = :direct`), or natural indirect effect
(`estimand = :indirect`) and report d-separation under the selected
conditioning set. When `state.query.intervention_preview` is non-empty,
evaluation runs non-destructively on the mutilated graph ``G_{\\overline{W}}``.

Load `CausalInference` for graphical analysis and `CausalDynamics` for an
accompanying `IdentificationResult` certificate on total-effect queries.
Adjustment results supply one inclusion-minimal set of observed nodes. Paths
use stable node IDs and omit the implicit common causes represented by
bidirected edges. `causal_edges`, `biasing_edges`, `open_edges`, and
`blocked_edges` retain the physical edge type and direction.

The returned status is `:identified`, `:not_identifiable` for a witnessed
non-identifiability result, or `:unsupported`. The latter includes a failed
search, distinguished by `identification_status = :not_identified_by_procedure`.
Conditioning controls path diagnostics and adjustment validation without
altering the target estimand.
"""
function evaluate_query(
    state::DAGState;
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    query = state.query
    length(query.exposure) == length(query.outcome) == 1 ||
        return _unsupported_query("Select one exposure and one outcome.")
    exposure = only(query.exposure)
    outcome = only(query.outcome)
    exposure != outcome || return _unsupported_query("Choose distinct exposure and outcome nodes.")
    state.semantics.graph_kind === :dag ||
        return _unsupported_query("Identification requires a directed acyclic graph.")
    if any(edge -> something(edge.lag, 0) != 0, state.semantics.edges) ||
            any(node -> haskey(node.metadata, :temporal_support), values(state.semantics.nodes))
        return _unsupported_query("Temporal identification requires a temporal model and query.")
    end
    latent = Set(query.latent)
    for node in values(state.semantics.nodes)
        node.node_type === Latent && push!(latent, node.id)
    end
    if any(id -> id in latent, (exposure, outcome)) || any(in(latent), query.conditioning)
        return _unsupported_query("Exposure, outcome and conditioning nodes must be observed.")
    end
    if exposure in query.conditioning || outcome in query.conditioning
        return _unsupported_query("Conditioning must exclude the exposure and outcome.")
    end

    adapter = Base.get_extension(@__MODULE__, :DAGMakieCausalInferenceExt)
    adapter === nothing && return _unsupported_query("Load CausalInference to evaluate this query.")
    return adapter.evaluate_state_query(
        state, exposure, outcome, latent;
        max_path_nodes, max_path_edges,
    )
end

"""
    preview_command(state::DAGState, command::Command; expected_revision=nothing)

Validate an edit and evaluate the proposed graph, returning `(; diff, result)`.
The original state, revisions and undo/redo stacks remain intact.
"""
function preview_command(
    state::DAGState,
    command::Command;
    expected_revision = nothing,
    max_path_nodes::Int = 40,
    max_path_edges::Int = max(160, 4 * max_path_nodes),
)
    history = if command isa Union{Undo, Redo}
        DAGHistory(copy(state.history.undo), copy(state.history.redo))
    else
        DAGHistory(DAGHistoryEntry[], DAGHistoryEntry[])
    end
    proposed = DAGState(
        state.semantics, state.layout, state.query, state.revision, state.semantic_revision, history,
    )
    diff = apply_command!(proposed, command; expected_revision)
    return (; diff, result = evaluate_query(proposed; max_path_nodes, max_path_edges))
end
