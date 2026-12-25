# SPDX-License-Identifier: MIT

using Makie: Figure, Point2f
using Graphs: SimpleDiGraph, SimpleGraph, add_edge!, nv

@testset "hierarchical plate layout" begin
    @testset "plates enclose members, stay disjoint, and place globals above" begin
        # 2 clusters (nodes 1, 2) pointing into 4 units (2 units x 2 nodes each)
        g = SimpleDiGraph(10)
        # Unit 1: nodes 3 -> 4 (cluster 1 -> 4)
        add_edge!(g, 3, 4)
        add_edge!(g, 1, 4)
        # Unit 2: nodes 5 -> 6 (cluster 1 -> 6)
        add_edge!(g, 5, 6)
        add_edge!(g, 1, 6)
        # Unit 3: nodes 7 -> 8 (cluster 2 -> 8)
        add_edge!(g, 7, 8)
        add_edge!(g, 2, 8)
        # Unit 4: nodes 9 -> 10 (cluster 2 -> 10)
        add_edge!(g, 9, 10)
        add_edge!(g, 2, 10)

        groups = Union{Nothing, Int}[nothing, nothing, 1, 1, 2, 2, 3, 3, 4, 4]
        res = hierarchical_plate_layout(
            g,
            groups;
            plate_padding = 0.35,
            plate_gap = 0.8,
            group_labels = Dict(1 => "Unit 1", 2 => "Unit 2", 3 => "Unit 3", 4 => "Unit 4"),
        )

        @test length(res.positions) == nv(g)
        @test length(res.plates) == 4
        @test [pl.label for pl in res.plates] == ["Unit 1", "Unit 2", "Unit 3", "Unit 4"]

        # Every plate strictly encloses its member vertices
        for pl in res.plates
            @test !isempty(pl.vertices)
            for v in pl.vertices
                p = res.positions[v]
                @test pl.xmin < p[1] < pl.xmax
                @test pl.ymin < p[2] < pl.ymax
            end
        end

        # Distinct plates do not overlap
        for i in 1:length(res.plates), j in (i + 1):length(res.plates)
            a = res.plates[i]
            b = res.plates[j]
            x_disjoint = (a.xmax <= b.xmin) || (b.xmax <= a.xmin)
            y_disjoint = (a.ymax <= b.ymin) || (b.ymax <= a.ymin)
            @test x_disjoint || y_disjoint
        end

        # Global nodes sit outside every plate and above the plates
        max_plate_top = maximum(pl.ymax for pl in res.plates)
        for v in (1, 2)
            p = res.positions[v]
            @test p[2] > max_plate_top
            for pl in res.plates
                inside = (pl.xmin <= p[1] <= pl.xmax) && (pl.ymin <= p[2] <= pl.ymax)
                @test !inside
            end
        end

        # Determinism check
        res2 = hierarchical_plate_layout(g, groups; plate_padding = 0.35, plate_gap = 0.8)
        @test res.positions == res2.positions
    end

    @testset "Dict membership, single-node plates, connected globals, and all-global fallback" begin
        g = SimpleDiGraph(5)
        add_edge!(g, 1, 2)  # global 1 -> global 2
        add_edge!(g, 2, 3)  # global 2 -> unit A
        add_edge!(g, 2, 4)  # global 2 -> unit B
        add_edge!(g, 4, 5)  # inside unit B

        dict_groups = Dict(3 => :A, 4 => :B, 5 => :B)
        res = hierarchical_plate_layout(g, dict_groups)
        @test length(res.plates) == 2
        @test Set([pl.group for pl in res.plates]) == Set([:A, :B])
        for pl in res.plates, v in pl.vertices
            p = res.positions[v]
            @test pl.xmin < p[1] < pl.xmax
            @test pl.ymin < p[2] < pl.ymax
        end
        max_plate_top = maximum(pl.ymax for pl in res.plates)
        for v in (1, 2)
            @test res.positions[v][2] > max_plate_top
        end

        # All-global (no plates)
        all_global = hierarchical_plate_layout(g, fill(nothing, nv(g)))
        @test isempty(all_global.plates)
        @test length(all_global.positions) == nv(g)

        # Validation errors
        @test_throws ArgumentError hierarchical_plate_layout(g, dict_groups; orientation = :unknown)
        @test_throws ArgumentError hierarchical_plate_layout(g, dict_groups; plate_padding = Inf)
        @test_throws ArgumentError hierarchical_plate_layout(g, dict_groups; node_gap = NaN)
        @test_throws ArgumentError hierarchical_plate_layout(g, [1, 2])
        @test_throws ArgumentError hierarchical_plate_layout(g, dict_groups; plate_padding = 0.0)
        @test_throws ArgumentError hierarchical_plate_layout(g, dict_groups; plate_gap = -0.1)
    end

    @testset "dagplot_hierarchical renders a Makie Figure" begin
        g = SimpleDiGraph(6)
        add_edge!(g, 1, 3)
        add_edge!(g, 1, 5)
        add_edge!(g, 2, 3)
        add_edge!(g, 3, 4)
        add_edge!(g, 5, 6)

        groups = Union{Nothing, Int}[nothing, 1, 1, 1, 2, 2]
        labels = ["U_c1", "A₁", "M₁", "Y₁", "A₂", "Y₂"]
        fig, ax, p = dagplot_hierarchical(
            g,
            groups;
            labels = labels,
            group_labels = Dict(1 => "Unit 1", 2 => "Unit 2"),
            title = "Nested units",
        )
        @test fig isa Figure
        @test length(p[:node_pos][]) == 6

        # Undirected graph also supported
        ug = SimpleGraph(3)
        add_edge!(ug, 1, 2)
        add_edge!(ug, 2, 3)
        fig_u, _ax_u, _p_u = dagplot_hierarchical(ug, [1, 1, 2]; labels = ["A", "B", "C"])
        @test fig_u isa Figure
    end

    @testset "tight axis limits, curved dense edges, and smart label alignment" begin
        # Plate 1 has a skip-layer edge 2 -> 4 passing straight through 3;
        # Global node 1 fans to 3 units.
        g = SimpleDiGraph(8)
        add_edge!(g, 1, 2)
        add_edge!(g, 1, 5)
        add_edge!(g, 1, 7)
        add_edge!(g, 2, 3)
        add_edge!(g, 3, 4)
        add_edge!(g, 2, 4)
        add_edge!(g, 5, 6)
        add_edge!(g, 7, 8)

        groups = Union{Nothing, Int}[nothing, 1, 1, 1, 2, 2, 3, 3]
        labels = ["G", "X₁", "M₁", "Y₁", "X₂", "Y₂", "X₃", "Y₃"]
        res = hierarchical_plate_layout(g, groups)
        fig, ax, p = dagplot_hierarchical(g, groups; labels = labels)
        @test fig isa Figure

        # Cross-layer / obstacle edge 2 -> 4 gets curved waypoints
        wps = p[:waypoints][]
        @test any(!isempty, wps)
        @test p[:nlabels_align][] isa Vector{Tuple{Symbol, Symbol}}
        @test length(p[:nlabels_align][]) == nv(g)

        # Axis limits tightly enclose plates + globals without huge outer margins
        xlim, ylim = ax.limits[]
        plate_xmin = minimum(pl.xmin for pl in res.plates)
        plate_xmax = maximum(pl.xmax for pl in res.plates)
        plate_ymin = minimum(pl.ymin for pl in res.plates)
        top_y = max(maximum(pl.ymax for pl in res.plates), res.positions[1][2])
        content_x = plate_xmax - plate_xmin
        content_y = top_y - plate_ymin
        @test xlim[1] <= plate_xmin
        @test xlim[2] >= plate_xmax
        @test ylim[1] <= plate_ymin
        @test ylim[2] >= top_y
        @test (xlim[2] - xlim[1]) < content_x + 0.35 * content_x + 1.0
        @test (ylim[2] - ylim[1]) < content_y + 0.45 * content_y + 1.0
    end

    @testset "dagplot_hierarchical on DAGState (latents, selection, bidirected edges)" begin
        state = DAGState(; graph_kind = :dag)
        apply_command!(state, AddNode(NodeID("G"), "Global"; node_type = Observed))
        apply_command!(state, AddNode(NodeID("U"), "Unmeasured"; node_type = Latent))
        apply_command!(state, AddNode(NodeID("A"), "Exposure"))
        apply_command!(state, AddNode(NodeID("Y"), "Outcome"))
        apply_command!(state, AddNode(NodeID("S"), "Selection"; metadata = Dict(:selection => true)))
        apply_command!(state, AddEdge(NodeID("G"), NodeID("A")))
        apply_command!(state, AddEdge(NodeID("U"), NodeID("A")))
        apply_command!(state, AddEdge(NodeID("U"), NodeID("Y")))
        apply_command!(state, AddEdge(NodeID("A"), NodeID("Y")))
        apply_command!(state, AddEdge(NodeID("Y"), NodeID("S")))
        apply_command!(state, AddEdge(NodeID("G"), NodeID("Y"); edge_type = Bidirected))
        apply_command!(state, SetQuery(DAGQuery(
            exposure = [NodeID("A")],
            outcome = [NodeID("Y")],
            latent = [NodeID("U")],
            conditioning = [NodeID("S")],
        )))

        groups = Dict(
            NodeID("U") => 1,
            NodeID("A") => 1,
            NodeID("Y") => 1,
            NodeID("S") => 1,
        )
        fig, ax, p = dagplot_hierarchical(
            state,
            groups;
            group_labels = Dict(1 => "Cluster 1"),
        )
        @test fig isa Figure
        @test length(p[:node_pos][]) == 5
        # Latent U (idx 2) styled as Latent; Selection S (idx 5) styled as :rect
        @test p[:node_color][][2] == DAGMakie.node_type_color(Latent)
        @test p[:node_marker][][5] === :rect
        @test p[:node_strokewidth][][5] >= 2.2
        if !(DAGMakie.Makie.current_backend() isa Missing)
            @test occursin("<svg", sprint(show, MIME("image/svg+xml"), fig))
        end

        # Vector groups also work directly on DAGState
        fig_v, _ax_v, p_v = dagplot_hierarchical(state, Union{Nothing, Symbol}[nothing, :u1, :u1, :u1, :u1])
        @test fig_v isa Figure
        @test length(p_v[:node_pos][]) == 5
    end

    @testset "Dense plate automatic label halo and expanded vertical spacing" begin
        # Dense 8-node, 24-edge DAG (density = 3.0 > 2.5)
        g_dense = SimpleDiGraph(8)
        for i in 1:7, j in (i + 1):8
            if (j - i) <= 4
                add_edge!(g_dense, i, j)
            end
        end
        @test ne(g_dense) / nv(g_dense) > 2.5
        groups = Dict(1 => nothing, 2 => nothing, 3 => :u, 4 => :u, 5 => :u, 6 => :u, 7 => :u, 8 => :u)
        fig_d, ax_d, p_d = dagplot_hierarchical(g_dense, groups;
            labels = ["G$i" for i in 1:8],
            group_labels = Dict(:u => "Unit"),
        )
        @test fig_d isa Figure
        # Dense plate draws white halo + foreground text overlays (2 per labelled node)
        n_text_dense = count(pl -> pl isa Makie.Text, ax_d.scene.plots)
        @test n_text_dense >= 1 + 2 * 8

        # Explicit label_halo = false suppresses halo overlays
        fig_no, ax_no, p_no = dagplot_hierarchical(g_dense, groups;
            labels = ["G$i" for i in 1:8],
            label_halo = false,
        )
        @test fig_no isa Figure
        n_text_no = count(pl -> pl isa Makie.Text, ax_no.scene.plots)
        @test n_text_no < n_text_dense
    end
end
