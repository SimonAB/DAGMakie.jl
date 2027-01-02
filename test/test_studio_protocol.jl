# SPDX-License-Identifier: MIT

using Test, DAGMakie
import Bonito, CairoMakie, CausalInference

@testset "Studio JSON protocol" begin
    ext = Base.get_extension(DAGMakie, :DAGMakieBonitoExt)
    initial = from_dagitty("dag { Z [pos=\"0,2\"]; X [exposure]; Y [outcome]; U [latent]; Z -> X; X -> Y }")
    a, b = ext.StudioSession(initial), ext.StudioSession(initial)
    revision = initial.revision
    function request(studio, op; revision=studio.state.revision, version=1, fields...)
        raw = Bonito.JSON.json((; version, request=1, revision, op, fields...))
        return Bonito.JSON.parse(Bonito.JSON.json(ext.studio_request(studio, raw)))
    end
    moved = request(a, "move_node"; id="X", position=[4.3,-2.2])
    @test moved["snapshot"]["revision"] == revision + 1
    @test moved["snapshot"]["semantic_revision"] == initial.semantic_revision
    @test moved["diff"] == Dict("semantics"=>false,"query"=>false,"layout"=>true)
    @test a.state.layout[NodeID("X")] == (4.3,-2.2)
    @test b.state.layout == initial.layout
    @test haskey(request(a,"undo";revision), "error")
    @test haskey(request(a,"undo";version=2), "error")
    @test haskey(request(a,"move_node"; id="X",position=Any[false,0]), "error")
    @test haskey(request(a,"add_edge";src="Y",dst="X"), "error")
    @test a.state.revision == revision + 1
    preview = request(a,"preview_edge";src="Z",dst="Y")
    @test haskey(preview, "preview")
    @test a.state.revision == revision + 1
    @test length(a.state.semantics.edges) == 2
    @test haskey(request(a,"toggle_role";id="Z",role="conditioning"), "snapshot")
    @test a.state.query.conditioning == [NodeID("Z")]
    @test initial.semantics.nodes[NodeID("U")].node_type == Observed
    @test haskey(request(a,"undo"), "snapshot")
    @test isempty(a.state.query.conditioning)
    @test haskey(request(a,"redo"), "snapshot")
    @test a.state.query.conditioning == [NodeID("Z")]
    @test haskey(request(a,"import_dagitty";code="dag { W }"), "snapshot")
    @test a.state.semantics.order == [NodeID("W")]
    @test haskey(request(a,"undo"), "snapshot")
    @test a.state.semantics.order == initial.semantics.order
    @test haskey(request(a,"import_julia";code=to_julia_code(initial)), "snapshot")
    @test haskey(request(a,"import_julia";code="error(\"must never run\")"), "error")
    indirect = request(a, "set_estimand"; estimand="indirect")["snapshot"]
    @test indirect["query"]["estimand"] == "indirect"
    @test indirect["identification"]["strategy"] == "indirect_zero"
    @test occursin("@dag begin", indirect["julia"]["text"])
    @test occursin("estimand = :indirect", indirect["julia"]["text"])
    @test !occursin("AddNode", indirect["julia"]["text"])
    reapplied = request(a, "import_julia"; code=indirect["julia"]["text"])["snapshot"]
    @test reapplied["query"]["estimand"] == "indirect"
    @test reapplied["identification"]["strategy"] == "indirect_zero"
    previewed = request(a, "toggle_role"; id="X", role="intervention_preview")["snapshot"]
    @test previewed["query"]["intervention_preview"] == ["X"]
    @test occursin("@dag begin", previewed["julia"]["text"])
    @test occursin("intervention_preview = X", previewed["julia"]["text"])
    @test !occursin("AddNode", previewed["julia"]["text"])
    reapplied_preview = request(a, "import_julia"; code=previewed["julia"]["text"])["snapshot"]
    @test reapplied_preview["query"]["intervention_preview"] == ["X"]
    @test reapplied_preview["query"]["estimand"] == "indirect"
    for format in ("svg","pdf")
        reply = request(a, "export_" * format)
        mimebytes = Bonito.base64decode(reply["download"]["data"])
        @test startswith(String(mimebytes[1:4]), format == "svg" ? "<?xm" : "%PDF")
    end
    session = Bonito.Session(Bonito.NoConnection(); asset_server=Bonito.NoServer())
    commands, _ = ext.studio_observables(session, initial)
    @test !isempty(Bonito.Observables.listeners(commands))
    close(session)
    @test isempty(Bonito.Observables.listeners(commands))
end

@testset "Studio SCM temporal support snapshot (#6)" begin
    ext = Base.get_extension(DAGMakie, :DAGMakieBonitoExt)
    @test ext !== nothing
    js_assets = ext.studio_js_assets()
    @test basename.(js_assets) == ["scm_notation.js", "studio.js"]
    @test all(isfile, js_assets)
    mixed = DAGState(; graph_kind=:digraph)
    apply_command!(mixed, AddNode(NodeID("A"), "Assignment";
        metadata=Dict(:temporal_support => :global, :value_representation => :attribute)))
    apply_command!(mixed, AddNode(NodeID("X"), "State";
        metadata=Dict(:temporal_support => :pointwise)))
    apply_command!(mixed, AddEdge(NodeID("A"), NodeID("X")))
    apply_command!(mixed, AddEdge(NodeID("X"), NodeID("X"); lag=1))
    studio = ext.StudioSession(mixed)
    snap = ext.studio_snapshot(studio)
    by_id = Dict(n.id => n for n in snap.nodes)
    @test by_id["A"].metadata["temporal_support"] == "global"
    @test by_id["X"].metadata["temporal_support"] == "pointwise"
    @test any(e -> e.src == "X" && e.dst == "X" && e.lag == 1, snap.edges)
end

@testset "Studio observation selection" begin
    node = Sys.which("node")
    if node === nothing
        @test_skip "node unavailable for Studio observation selection"
    else
        script = joinpath(@__DIR__, "observation_selection_test.js")
        palette = IOBuffer(Bonito.JSON.json(DAGMakie._observation_palette(false)))
        output = read(pipeline(`$node $script`; stdin = palette), String)
        @test occursin("ok", output)
    end
end

@testset "Workbench trajectory graph uses the readable Julia drawer" begin
    ext = Base.get_extension(DAGMakie, :DAGMakieBonitoExt)
    state = @dag begin
        graph_kind = :digraph
        A(t) → B(t)
        A → I
        I → B
        C → A
        C → B
        exposure = A
        outcome = B
    end
    for name in ("A", "B")
        apply_command!(state, SetNodeMetadata(NodeID(name),
            Dict(:referent_id => nothing, :value_representation => :trajectory)))
    end
    apply_command!(state, MoveNode(NodeID("I"), (1.82, -0.06)))
    code = ext.studio_snapshot(ext.StudioSession(state)).julia.text
    @test occursin("state = @dag begin", code)
    @test occursin("A(t) → B(t)", code)
    @test !occursin("AddNode", code)
    @test to_julia_code(from_julia_code(code)) == to_julia_code(state)
    @test_throws ArgumentError from_julia_code(replace(code, ":digraph" => "get_kind()"))
    @test_throws ArgumentError from_julia_code(replace(code, ":trajectory" => "get_value()"))
    @test_throws ArgumentError from_julia_code(replace(code, ":digraph" => ":dag", "B(t)" => "B(t+1)"))
end
