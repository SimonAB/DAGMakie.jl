# SPDX-License-Identifier: MIT

module DAGMakieCausalDynamicsQueryExt

using CausalDynamics: IdentificationResult, TotalEffectQuery, graph_fingerprint, semantic_fingerprint

function identification_certificate(graph, ids, latent, exposure, outcome, result)
    assumptions = [:correct_graph, :acyclic_nonparametric_scm, :latent_roles_as_declared]
    result.status === :identified && push!(assumptions, :positivity)
    graph_hash = graph_fingerprint(graph)
    return IdentificationResult(;
        query = TotalEffectQuery(Symbol(exposure.value), Symbol(outcome.value)),
        graph_hash,
        semantic_fingerprint = semantic_fingerprint(
            graph_hash, [id.value for id in ids], sort!(collect(latent)), exposure.value, outcome.value,
        ),
        adjustment = isempty(result.adjustment_sets) ? Symbol[] :
            [Symbol(id.value) for id in first(result.adjustment_sets)],
        mediators = [Symbol(id.value) for id in result.mediators],
        strategy = result.strategy,
        identifiable = result.status === :identified,
        identification_status = result.identification_status,
        assumptions,
    )
end

end # module
