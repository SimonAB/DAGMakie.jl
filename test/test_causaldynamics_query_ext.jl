# SPDX-License-Identifier: MIT

@testset "DAGMakieCausalDynamicsQueryExt" begin
    ext = Base.get_extension(DAGMakie, :DAGMakieCausalDynamicsQueryExt)
    @test ext !== nothing

    state = from_dagitty("dag { x [exposure]; y [outcome]; z -> x; z -> y; x -> y }")
    result = evaluate_query(state)

    @test result.status === :identified
    @test result.strategy === :backdoor
    @test result.certificate isa CausalDynamics.IdentificationResult
    @test result.certificate.identifiable
    @test result.certificate.strategy === :backdoor
    @test result.certificate.adjustment == [:z]
    @test result.certificate.graph_hash == CausalDynamics.graph_fingerprint(derive_graph(state).graph)
end
