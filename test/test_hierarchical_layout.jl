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
end
