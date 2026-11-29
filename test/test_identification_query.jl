# SPDX-License-Identifier: MIT

import CausalInference

@testset "DAG identification and preview" begin
    x, y, m, i, z = NodeID.(("x", "y", "m", "i", "z"))

    # Reference to DAGitty 0.3-4 GraphAnalyzer.listMsasTotalEffect,
    # dConnected and conditionalInstruments (https://cran.r-project.org/package=dagitty).
    backdoor = from_dagitty("dag { x [exposure]; y [outcome]; z -> x; z -> y; x -> y }")
    result = evaluate_query(backdoor)
    @test result.status === :identified
    @test result.strategy === :backdoor
    @test result.adjustment_sets == [[z]]
    @test [x, z, y] in result.open_paths
    @test (z, x, Directed) in result.open_edges
    @test (z, x, Directed) in result.biasing_edges
    @test (x, y, Directed) in result.causal_edges
    @test !((x, y, Directed) in result.biasing_edges)
    @test result.d_separated == false

    # Redundant ancestor of a sufficient backdoor node must be pruned to inclusion-minimal.
    redundant = from_dagitty(
        "dag { n1 [exposure]; n3 [outcome]; n6 -> n1; n6 -> n4; n4 -> n1; n4 -> n3; n1 -> n3; n1 -> n2; n2 -> n3; n2 -> n5; n5 -> n3 }"
    )
    red_res = evaluate_query(redundant)
    @test red_res.status === :identified
    @test red_res.strategy === :backdoor
    @test red_res.adjustment_sets == [[NodeID("n4")]]
    @test (NodeID("n1"), NodeID("n3"), Directed) in red_res.causal_edges
    @test (NodeID("n4"), NodeID("n1"), Directed) in red_res.biasing_edges

    adjusted = SetQuery(DAGQuery(exposure = [x], outcome = [y], conditioning = [z]))
    preview = preview_command(backdoor, adjusted)
    @test [x, z, y] in preview.result.blocked_paths
    @test (z, x, Directed) in preview.result.blocked_edges
    @test preview.diff.query_changed
    @test isempty(backdoor.query.conditioning)

    mbias = from_dagitty("dag { x [exposure]; y [outcome]; x <-> m <-> y; x -> y }")
    @test evaluate_query(mbias).adjustment_sets == [NodeID[]]
    mbias_dsep = from_dagitty("dag { x [exposure]; y [outcome]; x <-> m <-> y }")
    @test evaluate_query(mbias_dsep).d_separated == true
    @test [x, m, y] in evaluate_query(mbias_dsep).blocked_paths
    apply_command!(mbias_dsep, SetQuery(DAGQuery(exposure = [x], outcome = [y], conditioning = [m])))
    opened = evaluate_query(mbias_dsep)
    @test opened.d_separated == false
    @test [x, m, y] in opened.open_paths
    @test any(contains("M-bias"), opened.diagnostics)

    # DAGitty reports no adjustment set. Pearl's frontdoor criterion identifies
    # this effect using the observed mediator (https://pmc.ncbi.nlm.nih.gov/articles/PMC2836213/).
    frontdoor = from_dagitty("dag { x [exposure]; y [outcome]; x -> m -> y; x <-> y }")
    result = evaluate_query(frontdoor)
    @test result.status === :identified
    @test result.strategy === :frontdoor
    @test isempty(result.adjustment_sets)
    @test result.mediators == [m]

    iv = from_dagitty("dag { x [exposure]; y [outcome]; i -> x -> y; x <-> y }")
    result = evaluate_query(iv)
    @test result.instruments == [i]
    @test result.status === :not_identifiable
    @test result.strategy === :bow_hedge
    @test result.identification_status === :proved_nonidentifiable
    @test isempty(result.adjustment_sets)
    @test (x, y, Directed) in result.open_edges
    @test (x, y, Bidirected) in result.open_edges

    hidden = from_dagitty("dag { x [exposure]; y [outcome]; l [latent]; x -> l -> y; x <-> y }")
    result = evaluate_query(hidden)
    @test result.status === :unsupported
    @test result.identification_status === :not_identified_by_procedure
    @test isempty(result.mediators)

    apply_command!(backdoor, RenameNode(x, "Exposure"))
    apply_command!(backdoor, Undo())
    undo, redo = copy(backdoor.history.undo), copy(backdoor.history.redo)
    revision = backdoor.revision
    state_edges = copy(backdoor.semantics.edges)
    ghost = AddEdge(x, y; edge_type = Bidirected)
    preview = preview_command(backdoor, ghost; expected_revision = revision)
    @test preview.diff.semantic_revision == backdoor.semantic_revision + 1
    @test isempty(preview.result.adjustment_sets)
    @test backdoor.revision == revision
    @test backdoor.semantics.edges == state_edges
    @test backdoor.history.undo == undo
    @test backdoor.history.redo == redo
    @test_throws ArgumentError preview_command(backdoor, AddEdge(y, x))
    @test_throws ArgumentError preview_command(backdoor, ghost; expected_revision = revision - 1)

    unsupported = SetQuery(DAGQuery(exposure = [x], outcome = [y], conditioning = [z], latent = [z]))
    @test preview_command(backdoor, unsupported).result.identification_status === :unsupported_model_class

    dynamics = Base.get_extension(DAGMakie, :DAGMakieCausalDynamicsQueryExt)
    if dynamics !== nothing
        certificate = evaluate_query(frontdoor).certificate
        @test certificate.identifiable
        @test certificate.strategy === :frontdoor
        @test certificate.mediators == [:m]
        @test evaluate_query(iv).certificate.identification_status === :proved_nonidentifiable
        apply_command!(frontdoor, MoveNode(x, (2, 4)))
        @test evaluate_query(frontdoor).certificate.graph_hash == certificate.graph_hash
        @test evaluate_query(frontdoor).certificate.semantic_fingerprint == certificate.semantic_fingerprint
        apply_command!(frontdoor, SetQuery(DAGQuery(exposure = [x], outcome = [y], latent = [m])))
        @test evaluate_query(frontdoor).certificate.semantic_fingerprint != certificate.semantic_fingerprint
    end

    @testset "Cinelli, Forney & Pearl (2024) 18 good/bad control models" begin
        cinelli_models = [
            (1,  "dag { X [exposure]; Y [outcome]; Z -> X; Z -> Y; X -> Y }",                                  :identified,       [NodeID("Z")], true,  nothing),
            (2,  "dag { X [exposure]; Y [outcome]; U [latent]; U -> X; U -> Z; Z -> Y; X -> Y }",               :identified,       [NodeID("Z")], true,  nothing),
            (3,  "dag { X [exposure]; Y [outcome]; U [latent]; U -> Y; U -> Z; Z -> X; X -> Y }",               :identified,       [NodeID("Z")], true,  nothing),
            (4,  "dag { X [exposure]; Y [outcome]; Z -> X; Z -> M; X -> M; M -> Y }",                           :identified,       [NodeID("Z")], true,  nothing),
            (5,  "dag { X [exposure]; Y [outcome]; U [latent]; U -> X; U -> Z; Z -> M; X -> M; M -> Y }",       :identified,       [NodeID("Z")], true,  nothing),
            (6,  "dag { X [exposure]; Y [outcome]; U [latent]; U -> M; U -> Z; Z -> X; X -> M; M -> Y }",       :identified,       [NodeID("Z")], true,  nothing),
            (7,  "dag { X [exposure]; Y [outcome]; U1 [latent]; U2 [latent]; U1 -> X; U1 -> Z; U2 -> Y; U2 -> Z; X -> Y }", :identified, NodeID[], false, "M-bias"),
            (8,  "dag { X [exposure]; Y [outcome]; Z -> Y; X -> Y }",                                           :identified,       NodeID[],      true,  nothing),
            (9,  "dag { X [exposure]; Y [outcome]; Z -> X; X -> Y }",                                           :identified,       NodeID[],      true,  nothing),
            (10, "dag { X [exposure]; Y [outcome]; U [latent]; Z -> X; U -> X; U -> Y; X -> Y }",               :not_identifiable, nothing,       false, "bow hedge"),
            (11, "dag { X [exposure]; Y [outcome]; X -> Z; Z -> Y }",                                           :identified,       NodeID[],      false, "overcontrol bias"),
            (12, "dag { X [exposure]; Y [outcome]; X -> M; M -> Y; M -> Z }",                                   :identified,       NodeID[],      false, "overcontrol bias"),
            (13, "dag { X [exposure]; Y [outcome]; Z -> M; X -> M; M -> Y }",                                   :identified,       NodeID[],      true,  nothing),
            (14, "dag { X [exposure]; Y [outcome]; X -> Z; X -> Y }",                                           :identified,       NodeID[],      true,  nothing),
            (15, "dag { X [exposure]; Y [outcome]; U [latent]; X -> Z; U -> X; U -> Y; X -> Y }",               :not_identifiable, nothing,       false, "bow hedge"),
            (16, "dag { X [exposure]; Y [outcome]; U [latent]; X -> Y; U -> Y; X -> Z; U -> Z }",               :identified,       NodeID[],      false, "selection bias"),
            (17, "dag { X [exposure]; Y [outcome]; X -> Y; Y -> Z }",                                           :identified,       NodeID[],      false, "case-control bias"),
            (18, "dag { X [exposure]; Y [outcome]; X -> Y; X -> Z; Y -> Z }",                                   :identified,       NodeID[],      false, "selection"),
        ]
        for (model_id, spec, exp_status, exp_adj, exp_z_valid, exp_diag) in cinelli_models
            st = from_dagitty(spec)
            r0 = evaluate_query(st)
            rz = preview_command(st, SetQuery(DAGQuery(
                exposure = st.query.exposure,
                outcome = st.query.outcome,
                conditioning = [NodeID("Z")],
                latent = st.query.latent,
            ))).result
            adj = isempty(r0.adjustment_sets) ? nothing : first(r0.adjustment_sets)
            z_valid = !any(contains("fails the total-effect adjustment criterion"), rz.diagnostics)
            @test r0.status === exp_status
            @test adj == exp_adj
            @test z_valid == exp_z_valid
            if exp_diag !== nothing
                @test any(contains(exp_diag), rz.diagnostics)
            end
        end
    end

    @testset "Controlled direct effect identification" begin
        # User's 5-node graph: 5->1, 5->4, 4->1, 4->3, 1->2->3, 1->3
        g5 = from_dagitty(
            "dag { n1 [exposure]; n3 [outcome]; n5 -> n1; n5 -> n4; n4 -> n1; n4 -> n3; n1 -> n2; n2 -> n3; n1 -> n3 }"
        )
        apply_command!(g5, SetQuery(DAGQuery(exposure = [NodeID("n1")], outcome = [NodeID("n3")], estimand = :direct)))
        rd = evaluate_query(g5)
        @test rd.status === :identified
        @test rd.strategy === :direct_adjustment
        @test length(rd.adjustment_sets) == 1
        @test Set(only(rd.adjustment_sets)) == Set([NodeID("n2"), NodeID("n4")])
        @test rd.mediators == [NodeID("n2")]
        @test rd.causal_edges == [(NodeID("n1"), NodeID("n3"), Directed)]
        @test (NodeID("n1"), NodeID("n2"), Directed) in rd.biasing_edges
        @test (NodeID("n4"), NodeID("n1"), Directed) in rd.biasing_edges

        # Conditioning on {n2, n4} blocks both indirect and backdoor paths for direct effect
        rd_adj = preview_command(g5, SetQuery(DAGQuery(
            exposure = [NodeID("n1")], outcome = [NodeID("n3")],
            conditioning = [NodeID("n2"), NodeID("n4")], estimand = :direct,
        ))).result
        @test isempty(rd_adj.biasing_edges)
        @test rd_adj.causal_edges == [(NodeID("n1"), NodeID("n3"), Directed)]
        @test !any(contains("fails the direct-effect"), rd_adj.diagnostics)

        # No direct edge X -> Y => direct effect is identically zero
        no_direct = from_dagitty("dag { X [exposure]; Y [outcome]; X -> M; M -> Y }")
        apply_command!(no_direct, SetQuery(DAGQuery(exposure = [NodeID("X")], outcome = [NodeID("Y")], estimand = :direct)))
        rz = evaluate_query(no_direct)
        @test rz.status === :identified
        @test rz.strategy === :direct_zero
        @test rz.adjustment_sets == [NodeID[]]

        # Mediator-outcome latent confounding => conditioning on M opens X -> M <- U -> Y
        m_conf = from_dagitty("dag { X [exposure]; Y [outcome]; U [latent]; X -> M; M -> Y; X -> Y; U -> M; U -> Y }")
        apply_command!(m_conf, SetQuery(DAGQuery(
            exposure = [NodeID("X")], outcome = [NodeID("Y")],
            latent = [NodeID("U")], estimand = :direct,
        )))
        rmc = evaluate_query(m_conf)
        @test rmc.status === :unsupported
        @test isempty(rmc.adjustment_sets)

        # Preview do(·) surgery updates adjustment sets on the mutilated graph G_{\bar{W}}
        do_x = preview_command(g5, SetQuery(DAGQuery(
            exposure = [NodeID("n1")], outcome = [NodeID("n3")],
            intervention_preview = [NodeID("n1")], estimand = :total,
        ))).result
        @test do_x.status === :identified
        @test do_x.adjustment_sets == [NodeID[]]
        @test any(contains("do("), do_x.diagnostics)

        # Preview do(n2) in direct mode severs n1 -> n2, so only {n4} is needed
        do_m = preview_command(g5, SetQuery(DAGQuery(
            exposure = [NodeID("n1")], outcome = [NodeID("n3")],
            intervention_preview = [NodeID("n2")], estimand = :direct,
        ))).result
        @test do_m.status === :identified
        @test do_m.adjustment_sets == [[NodeID("n4")]]
    end

    @testset "Natural indirect effect (Pearl mediation formula)" begin
        # Cinelli Model 4 + direct edge: 4->1, 4->2, 1->2->3, 1->3
        g4 = from_dagitty("dag { n1 [exposure]; n3 [outcome]; n4 -> n1; n4 -> n2; n1 -> n2; n2 -> n3; n1 -> n3 }")
        apply_command!(g4, SetQuery(DAGQuery(exposure = [NodeID("n1")], outcome = [NodeID("n3")], estimand = :indirect)))
        ri = evaluate_query(g4)
        @test ri.status === :identified
        @test ri.strategy === :mediation_formula
        @test ri.mediators == [NodeID("n2")]
        @test ri.adjustment_sets == [[NodeID("n4")]]
        @test (NodeID("n1"), NodeID("n2"), Directed) in ri.causal_edges
        @test (NodeID("n2"), NodeID("n3"), Directed) in ri.causal_edges
        @test !((NodeID("n1"), NodeID("n3"), Directed) in ri.causal_edges)

        # No indirect path => NIE = 0
        direct_only = from_dagitty("dag { X [exposure]; Y [outcome]; X -> Y }")
        apply_command!(direct_only, SetQuery(DAGQuery(exposure = [NodeID("X")], outcome = [NodeID("Y")], estimand = :indirect)))
        r0 = evaluate_query(direct_only)
        @test r0.status === :identified
        @test r0.strategy === :indirect_zero

        # Latent mediator-outcome confounder => NIE not identifiable by mediation formula
        m_conf = from_dagitty("dag { X [exposure]; Y [outcome]; U [latent]; X -> M; M -> Y; X -> Y; U -> M; U -> Y }")
        apply_command!(m_conf, SetQuery(DAGQuery(
            exposure = [NodeID("X")], outcome = [NodeID("Y")],
            latent = [NodeID("U")], estimand = :indirect,
        )))
        @test evaluate_query(m_conf).status === :unsupported
    end
end
