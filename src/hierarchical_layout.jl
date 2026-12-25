# SPDX-License-Identifier: MIT

"""
Hierarchical / nested-unit plate layout and plotting for causal DAGs.

Plots nested units or clusters inside non-overlapping plate bounding boxes,
with global or shared nodes placed above the plates. Graph-only and completely
independent of CausalDynamics.
"""

using Makie: Figure, Axis, Point2f, RGBAf, poly!, lines!, text!, xlims!, ylims!
using Statistics: mean

const _PLATE_FILL_DEFAULT = RGBAf(0.95f0, 0.96f0, 0.98f0, 0.72f0)
const _PLATE_STROKE_DEFAULT = "#94a3b8"
const _PLATE_LABEL_COLOR_DEFAULT = "#334155"

"""
    hierarchical_plate_layout(g, groups; plate_padding=0.35, plate_gap=0.8, group_labels=nothing, layer_gap=2.0, node_gap=1.6, global_gap=1.2, orientation=:lr)
        -> (; positions, plates)

Compute deterministic non-overlapping positions and plate bounding boxes for a
hierarchical or nested-unit graph `g`.

# Arguments
- `g::Graphs.AbstractGraph`: Directed or undirected graph with `nv(g)` vertices.
- `groups`: Group/unit membership per vertex, given either as an `AbstractVector`
  of length `nv(g)` or an `AbstractDict` keyed by vertex index `1:nv(g)`.
  Vertices with `nothing` or `missing` (or omitted from a `Dict`) are treated as
  global/shared nodes and placed above all plates.

# Keyword Arguments
- `plate_padding::Real = 0.35`: Margin inside each plate around its member nodes.
- `plate_gap::Real = 0.8`: Horizontal gap between adjacent plate bounding boxes.
- `group_labels = nothing`: Optional `AbstractDict` (`group => label`) or
  `AbstractVector` of plate labels. Defaults to `string(group)`.
- `layer_gap::Real = 2.0`: Spacing between layered columns inside each plate.
- `node_gap::Real = 1.6`: Within-layer spacing inside each plate and across global nodes.
- `global_gap::Real = 1.2`: Vertical gap between the top of the highest plate and global nodes.
- `orientation::Symbol = :lr`: Layout orientation inside each plate (`:lr`, `:rl`, `:tb`, `:bt`).

# Returns
Named tuple `(; positions, plates)` where:
- `positions::Vector{Point2f}` has length `nv(g)`.
- `plates` is a vector of `(; group, label, xmin, xmax, ymin, ymax, vertices)`.
"""
function hierarchical_plate_layout(
    g::Graphs.AbstractGraph,
    groups;
    plate_padding::Real = 0.35,
    plate_gap::Real = 0.8,
    group_labels = nothing,
    layer_gap::Real = 2.0,
    node_gap::Real = 1.6,
    global_gap::Real = 1.2,
    orientation::Symbol = :lr,
)
    pad = Float64(plate_padding)
    gap = Float64(plate_gap)
    ggap = Float64(global_gap)
    isfinite(pad) && pad > 0 || throw(ArgumentError("plate_padding must be finite and positive; got $plate_padding"))
    isfinite(gap) && gap >= 0 || throw(ArgumentError("plate_gap must be finite and non-negative; got $plate_gap"))
    isfinite(ggap) && ggap > 0 || throw(ArgumentError("global_gap must be finite and positive; got $global_gap"))
    isfinite(layer_gap) && layer_gap > 0 || throw(ArgumentError("layer_gap must be finite and positive"))
    isfinite(node_gap) && node_gap > 0 || throw(ArgumentError("node_gap must be finite and positive"))
    orientation in (:lr, :rl, :tb, :bt) || throw(ArgumentError("orientation must be :lr, :rl, :tb or :bt"))

    base_g = g isa MixedGraph ? g.directed : g
    n = Graphs.nv(base_g)
    PlateEntry = NamedTuple{
        (:group, :label, :xmin, :xmax, :ymin, :ymax, :vertices),
        Tuple{Any, String, Float64, Float64, Float64, Float64, Vector{Int}},
    }

    if n == 0
        return (positions = Point2f[], plates = PlateEntry[])
    end

    membership = _normalize_plate_groups(groups, n)
    ordered_groups, group_vertices, global_vertices = _partition_plate_vertices(membership)

    if isempty(ordered_groups)
        lay = compute_graph_layout(
            base_g;
            orientation = orientation,
            layer_gap = layer_gap,
            node_gap = node_gap,
        )
        return (positions = lay.positions, plates = PlateEntry[])
    end

    resolved_labels = _resolve_plate_labels(ordered_groups, group_labels)
    positions = Vector{Point2f}(undef, n)
    plates = PlateEntry[]

    label_headroom = 0.28
    cursor_x = 0.0

    for (plate_idx, grp) in enumerate(ordered_groups)
        verts = group_vertices[grp]
        local_pos = _layout_plate_subgraph(
            base_g, verts;
            orientation = orientation,
            layer_gap = layer_gap,
            node_gap = node_gap,
        )

        raw_xmin = minimum(Float64(p[1]) for p in local_pos)
        raw_xmax = maximum(Float64(p[1]) for p in local_pos)
        raw_ymin = minimum(Float64(p[2]) for p in local_pos)
        raw_ymax = maximum(Float64(p[2]) for p in local_pos)
        y_mid = 0.5 * (raw_ymin + raw_ymax)

        dx = cursor_x + pad - raw_xmin
        dy = -y_mid

        for (local_i, v) in enumerate(verts)
            p = local_pos[local_i]
            positions[v] = Point2f(Float64(p[1]) + dx, Float64(p[2]) + dy)
        end

        xmin = cursor_x
        xmax = raw_xmax + dx + pad
        ymin = (raw_ymin + dy) - pad
        ymax = (raw_ymax + dy) + pad + label_headroom

        push!(plates, (
            group = grp,
            label = resolved_labels[plate_idx],
            xmin = xmin,
            xmax = xmax,
            ymin = ymin,
            ymax = ymax,
            vertices = verts,
        ))
        cursor_x = xmax + gap
    end

    # Centre the plate row horizontally around x = 0.
    total_xmin = plates[1].xmin
    total_xmax = plates[end].xmax
    x_shift = -0.5 * (total_xmin + total_xmax)

    if abs(x_shift) > 0
        for plate_idx in eachindex(plates)
            pl = plates[plate_idx]
            for v in pl.vertices
                p = positions[v]
                positions[v] = Point2f(Float64(p[1]) + x_shift, Float64(p[2]))
            end
            plates[plate_idx] = (
                group = pl.group,
                label = pl.label,
                xmin = pl.xmin + x_shift,
                xmax = pl.xmax + x_shift,
                ymin = pl.ymin,
                ymax = pl.ymax,
                vertices = pl.vertices,
            )
        end
    end

    if !isempty(global_vertices)
        plate_top = maximum(pl.ymax for pl in plates)
        plate_span = plates[end].xmax - plates[1].xmin
        _place_global_nodes!(
            positions,
            base_g,
            global_vertices,
            plate_top,
            plate_span;
            global_gap = ggap,
            layer_gap = layer_gap,
            node_gap = node_gap,
            orientation = orientation,
        )
    end

    return (positions = positions, plates = plates)
end

function _normalize_plate_groups(groups, n::Int)
    membership = Vector{Any}(undef, n)
    if groups isa AbstractVector
        length(groups) == n || throw(ArgumentError(
            "groups length ($(length(groups))) must equal graph vertex count ($n)",
        ))
        for (i, val) in enumerate(groups)
            membership[i] = (val === nothing || ismissing(val)) ? nothing : val
        end
    elseif groups isa AbstractDict
        fill!(membership, nothing)
        for (k, val) in groups
            k isa Integer || throw(ArgumentError("group Dict keys must be vertex integers; got $(typeof(k))"))
            idx = Int(k)
            (1 <= idx <= n) || throw(ArgumentError("vertex key $idx out of range 1:$n"))
            membership[idx] = (val === nothing || ismissing(val)) ? nothing : val
        end
    else
        throw(ArgumentError(
            "groups must be an AbstractVector of length nv(g) or an AbstractDict mapping vertex => group; got $(typeof(groups))",
        ))
    end
    return membership
end

function _partition_plate_vertices(membership::Vector{Any})
    group_vertices = Dict{Any, Vector{Int}}()
    seen_order = Any[]
    global_vertices = Int[]

    for (v, grp) in enumerate(membership)
        if grp === nothing
            push!(global_vertices, v)
        else
            if !haskey(group_vertices, grp)
                group_vertices[grp] = Int[]
                push!(seen_order, grp)
            end
            push!(group_vertices[grp], v)
        end
    end

    ordered_groups = _sort_plate_groups(seen_order)
    return ordered_groups, group_vertices, global_vertices
end

function _sort_plate_groups(groups::Vector{Any})
    length(groups) <= 1 && return groups
    if all(g -> g isa Real, groups) ||
       all(g -> g isa Symbol, groups) ||
       all(g -> g isa AbstractString, groups)
        return sort(groups)
    end
    try
        return sort(groups)
    catch
        return groups
    end
end

function _resolve_plate_labels(ordered_groups::Vector{Any}, group_labels)
    if group_labels === nothing
        return String[string(g) for g in ordered_groups]
    elseif group_labels isa AbstractDict
        return String[string(get(group_labels, g, g)) for g in ordered_groups]
    elseif group_labels isa AbstractVector
        labels = String[]
        if all(g -> g isa Integer && 1 <= g <= length(group_labels), ordered_groups)
            for g in ordered_groups
                push!(labels, string(group_labels[g]))
            end
        elseif length(group_labels) == length(ordered_groups)
            for lbl in group_labels
                push!(labels, string(lbl))
            end
        else
            throw(ArgumentError(
                "group_labels vector length ($(length(group_labels))) does not match number of groups ($(length(ordered_groups)))",
            ))
        end
        return labels
    else
        throw(ArgumentError("group_labels must be nothing, an AbstractDict, or an AbstractVector"))
    end
end

function _layout_plate_subgraph(
    g::Graphs.AbstractGraph,
    verts::Vector{Int};
    orientation::Symbol,
    layer_gap::Real,
    node_gap::Real,
)
    length(verts) == 1 && return Point2f[Point2f(0.0f0, 0.0f0)]
    subg, _vmap = Graphs.induced_subgraph(g, verts)
    lay = compute_graph_layout(
        subg;
        orientation = orientation,
        layer_gap = layer_gap,
        node_gap = node_gap,
    )
    return lay.positions
end

function _place_global_nodes!(
    positions::Vector{Point2f},
    g::Graphs.AbstractGraph,
    global_vertices::Vector{Int},
    plate_top::Float64,
    plate_span::Float64;
    global_gap::Float64,
    layer_gap::Real,
    node_gap::Real,
    orientation::Symbol,
)
    global_set = Set(global_vertices)
    subg, _vmap = Graphs.induced_subgraph(g, global_vertices)

    if Graphs.ne(subg) == 0
        scored = map(global_vertices) do v
            nbr_xs = Float64[]
            for u in Graphs.outneighbors(g, v)
                u in global_set || push!(nbr_xs, Float64(positions[u][1]))
            end
            if Graphs.is_directed(g)
                for u in Graphs.inneighbors(g, v)
                    u in global_set || push!(nbr_xs, Float64(positions[u][1]))
                end
            end
            mean_x = isempty(nbr_xs) ? 0.0 : mean(nbr_xs)
            (mean_x, v)
        end
        sort!(scored)
        k = length(scored)
        spacing = k > 1 ? max(Float64(node_gap), plate_span / k) : 0.0
        half_w = 0.5 * (k - 1) * spacing
        y = plate_top + global_gap
        for (i, (_mx, v)) in enumerate(scored)
            x = k == 1 ? 0.0 : -half_w + (i - 1) * spacing
            positions[v] = Point2f(x, y)
        end
        return positions
    end

    lay = compute_graph_layout(
        subg;
        orientation = orientation,
        layer_gap = layer_gap,
        node_gap = node_gap,
    )
    g_pos = lay.positions
    x_min = minimum(Float64(p[1]) for p in g_pos)
    x_max = maximum(Float64(p[1]) for p in g_pos)
    y_min = minimum(Float64(p[2]) for p in g_pos)
    dx = -0.5 * (x_min + x_max)
    dy = (plate_top + global_gap) - y_min
    for (local_i, v) in enumerate(global_vertices)
        p = g_pos[local_i]
        positions[v] = Point2f(Float64(p[1]) + dx, Float64(p[2]) + dy)
    end
    return positions
end

function _rounded_plate_polygon(
    xmin::Float64,
    ymin::Float64,
    xmax::Float64,
    ymax::Float64;
    radius::Float64 = 0.14,
    n_arc::Int = 6,
)
    r = min(radius, 0.25 * (xmax - xmin), 0.25 * (ymax - ymin))
    r <= 0 && return Point2f[
        Point2f(xmin, ymin),
        Point2f(xmax, ymin),
        Point2f(xmax, ymax),
        Point2f(xmin, ymax),
    ]

    pts = Point2f[]
    corners = (
        (xmax - r, ymin + r, -π / 2, 0.0),
        (xmax - r, ymax - r, 0.0, π / 2),
        (xmin + r, ymax - r, π / 2, π),
        (xmin + r, ymin + r, π, 3π / 2),
    )
    for (cx, cy, a0, a1) in corners
        for θ in range(a0, a1; length = n_arc)
            push!(pts, Point2f(cx + r * cos(θ), cy + r * sin(θ)))
        end
    end
    return pts
end

function _hierarchical_edge_routing(
    g::Graphs.AbstractGraph,
    positions::Vector{Point2f},
    layout_res,
)
    routing = Dict{Tuple{Int, Int}, EdgeRoutingSpec}()
    base_g = g isa MixedGraph ? g.directed : g
    (!Graphs.is_directed(base_g) || Graphs.ne(base_g) == 0) && return routing

    vertex_plate = Dict{Int, Int}()
    for (plate_idx, pl) in enumerate(layout_res.plates)
        for v in pl.vertices
            vertex_plate[v] = plate_idx
        end
    end

    n = Graphs.nv(base_g)
    for edge in Graphs.edges(base_g)
        s = Graphs.src(edge)
        d = Graphs.dst(edge)
        s == d && continue

        p1 = positions[s]
        p2 = positions[d]
        dx = Float64(p2[1] - p1[1])
        dy = Float64(p2[2] - p1[2])
        L = hypot(dx, dy)
        L <= 1e-6 && continue

        ux, uy = dx / L, dy / L
        # `+perp` matches `:left` in `_bow_side_sign`.
        px, py = -uy, ux

        best_obs_dist = 0.55
        best_obs_signed = 0.0
        has_obstacle = false
        for w in 1:n
            (w == s || w == d) && continue
            pw = positions[w]
            dwx = Float64(pw[1] - p1[1])
            dwy = Float64(pw[2] - p1[2])
            t = (dwx * ux + dwy * uy) / L
            (0.05 < t < 0.95) || continue
            signed_perp = dwx * px + dwy * py
            abs_perp = abs(signed_perp)
            if abs_perp < best_obs_dist
                best_obs_dist = abs_perp
                best_obs_signed = signed_perp
                has_obstacle = true
            end
        end

        if has_obstacle
            if abs(best_obs_signed) < 0.08
                side = py >= 0 ? :left : :right
                routing[(s, d)] = CurvedEdge(bow = 0.18, side = side)
            else
                side = best_obs_signed > 0 ? :right : :left
                routing[(s, d)] = CurvedEdge(bow = 0.16, side = side)
            end
            continue
        end

        if Graphs.has_edge(base_g, d, s)
            routing[(s, d)] = CurvedEdge(bow = 0.16, side = :left)
            continue
        end

        if g isa MixedGraph && has_bidirected_edge(g, s, d)
            routing[(s, d)] = CurvedEdge(bow = 0.12, side = s < d ? :right : :left)
            continue
        end

        ps = get(vertex_plate, s, 0)
        pd = get(vertex_plate, d, 0)
        if ps != 0 && pd != 0 && ps != pd
            routing[(s, d)] = CurvedEdge(bow = 0.12, side = py >= 0 ? :left : :right)
        elseif ps == 0 && pd != 0 && Graphs.outdegree(base_g, s) >= 3
            cx = mean(Float64(positions[v][1]) for v in Graphs.outneighbors(base_g, s))
            if abs(Float64(p2[1]) - cx) > 0.25
                want_right = Float64(p2[1]) > cx
                side = (want_right == (px >= 0)) ? :left : :right
                routing[(s, d)] = CurvedEdge(bow = 0.10, side = side)
            end
        elseif pd == 0 && ps != 0 && Graphs.indegree(base_g, d) >= 3
            cx = mean(Float64(positions[v][1]) for v in Graphs.inneighbors(base_g, d))
            if abs(Float64(p1[1]) - cx) > 0.25
                want_right = Float64(p1[1]) > cx
                side = (want_right == (px >= 0)) ? :left : :right
                routing[(s, d)] = CurvedEdge(bow = 0.10, side = side)
            end
        elseif ps != 0 && ps == pd && L > 2.4 && Graphs.ne(base_g) >= 4
            routing[(s, d)] = CurvedEdge(bow = 0.11, side = py >= 0 ? :left : :right)
        end
    end

    return routing
end

function _hierarchical_label_aligns(
    g::Graphs.AbstractGraph,
    layout_res,
    routing_specs::Dict{Tuple{Int, Int}, EdgeRoutingSpec},
)
    positions = layout_res.positions
    n = Graphs.nv(g)
    n == 0 && return Tuple{Symbol, Symbol}[]

    base_g = g isa MixedGraph ? g.directed : g
    edge_angles = [Float64[] for _ in 1:n]

    edge_waypoints = if Graphs.is_directed(base_g) && !isempty(routing_specs)
        wps, _ = _compute_edge_routing(base_g, positions; edge_routing = routing_specs, routing = :quadratic)
        wps
    else
        Dict{Tuple{Int, Int}, Vector{Point2f}}()
    end

    for edge in Graphs.edges(base_g)
        s = Graphs.src(edge)
        d = Graphs.dst(edge)
        s == d && continue
        wps = get(edge_waypoints, (s, d), Point2f[])
        if !isempty(wps)
            p_dep = wps[1]
            p_arr = wps[end]
            push!(edge_angles[s], atan(Float64(p_dep[2] - positions[s][2]), Float64(p_dep[1] - positions[s][1])))
            push!(edge_angles[d], atan(Float64(p_arr[2] - positions[d][2]), Float64(p_arr[1] - positions[d][1])))
        else
            push!(edge_angles[s], atan(Float64(positions[d][2] - positions[s][2]), Float64(positions[d][1] - positions[s][1])))
            push!(edge_angles[d], atan(Float64(positions[s][2] - positions[d][2]), Float64(positions[s][1] - positions[d][1])))
        end
    end

    if g isa MixedGraph
        for (i, j) in _sorted_bidirected_edges(g)
            path = compute_bidirected_path(Point2f(positions[i]), Point2f(positions[j]))
            length(path) >= 2 || continue
            ti = path[2] - path[1]
            tj = path[end - 1] - path[end]
            push!(edge_angles[i], atan(Float64(ti[2]), Float64(ti[1])))
            push!(edge_angles[j], atan(Float64(tj[2]), Float64(tj[1])))
        end
    end

    aligns = Vector{Tuple{Symbol, Symbol}}(undef, n)
    for v in 1:n
        if isempty(edge_angles[v])
            aligns[v] = (:right, :bottom)
        else
            aligns[v] = _angle_to_alignment(_find_best_gap_midpoint(edge_angles[v]))
        end
    end
    return aligns
end

function _tighten_hierarchical_limits!(
    ax,
    g::Graphs.AbstractGraph,
    layout_res,
    p,
    nlabels,
    nlabels_align,
    nlabels_distance,
    nlabels_fontsize,
    extra_points::Vector{Point2f};
    outer_labels::Bool,
    user_padding,
)
    positions = layout_res.positions
    isempty(positions) && return ax

    raw_to_px = _plot_to_px(p)
    effective_to_px = raw_to_px === _default_to_px ? nothing : raw_to_px
    px_size = _estimate_axis_pixel_size(ax)

    if outer_labels && nlabels !== nothing && !isempty(nlabels)
        x_min, x_max, y_min, y_max = compute_label_bounds(
            positions,
            String.(nlabels),
            nlabels_align,
            nlabels_distance,
            nlabels_fontsize;
            to_px = effective_to_px,
            pixel_size = px_size,
            extra_points = extra_points,
        )
    else
        xs = [Float64(pt[1]) for pt in positions]
        ys = [Float64(pt[2]) for pt in positions]
        x_min, x_max = extrema(xs)
        y_min, y_max = extrema(ys)
        for pt in extra_points
            x_min = min(x_min, Float64(pt[1]))
            x_max = max(x_max, Float64(pt[1]))
            y_min = min(y_min, Float64(pt[2]))
            y_max = max(y_max, Float64(pt[2]))
        end
    end

    for pl in layout_res.plates
        x_min = min(x_min, pl.xmin)
        x_max = max(x_max, pl.xmax)
        y_min = min(y_min, pl.ymin)
        y_max = max(y_max, pl.ymax)
    end

    xs_nodes = [Float64(pt[1]) for pt in positions]
    ys_nodes = [Float64(pt[2]) for pt in positions]
    sx, sy = _pixel_to_data_scale(xs_nodes, ys_nodes; to_px = effective_to_px, pixel_size = px_size)
    resolved_node_sizes = _plot_attr(p, :node_size, outer_labels ? OUTER_LABEL_NODE_SIZE : DEFAULT_NODE_SIZE)
    max_node_px = resolved_node_sizes isa AbstractVector ?
        maximum(_marker_extent_px(s) for s in resolved_node_sizes) :
        _marker_extent_px(resolved_node_sizes)
    r_data = min(0.45, 0.5 * max_node_px * max(abs(sx), abs(sy)))
    for pt in positions
        x_min = min(x_min, Float64(pt[1]) - r_data)
        x_max = max(x_max, Float64(pt[1]) + r_data)
        y_min = min(y_min, Float64(pt[2]) - r_data)
        y_max = max(y_max, Float64(pt[2]) + r_data)
    end

    x_span = max(x_max - x_min, 1e-3)
    y_span = max(y_max - y_min, 1e-3)
    pad_frac = user_padding === nothing ? 0.04 : Float64(user_padding)
    pad_x = max(pad_frac * x_span, x_span < 0.5 ? 0.35 : 0.12)
    pad_y = max(pad_frac * y_span, y_span < 0.5 ? 0.35 : 0.12)

    xlims!(ax, x_min - pad_x, x_max + pad_x)
    ylims!(ax, y_min - pad_y, y_max + pad_y)
    return ax
end

"""
    dagplot_hierarchical(g, groups; labels=nothing, group_labels=nothing, kwargs...)
        -> (fig, ax, p)

Plot a graph `g` with nested unit/cluster plates computed by
[`hierarchical_plate_layout`](@ref). Plate bounding boxes are drawn underneath the
nodes and edges, with global/shared nodes placed above all plates.
"""
function dagplot_hierarchical(
    g::Graphs.AbstractGraph,
    groups;
    figure_size::Tuple{Int, Int} = (680, 460),
    labels = nothing,
    group_labels = nothing,
    kwargs...,
)
    fig = Figure(size = figure_size)
    ax = Axis(fig[1, 1])
    p = dagplot_hierarchical!(
        ax,
        g,
        groups;
        labels = labels,
        group_labels = group_labels,
        kwargs...,
    )
    return fig, ax, p
end

"""
    dagplot_hierarchical!(ax, g, groups; labels=nothing, group_labels=nothing, kwargs...)

Plot a hierarchical plate diagram into an existing Makie `Axis`.
"""
function dagplot_hierarchical!(
    ax,
    g::Graphs.AbstractGraph,
    groups;
    labels = nothing,
    group_labels = nothing,
    plate_padding::Real = 0.35,
    plate_gap::Real = 0.8,
    layer_gap::Real = 2.0,
    node_gap::Union{Nothing, Real} = nothing,
    global_gap::Real = 1.2,
    orientation::Symbol = :lr,
    plate_color = _PLATE_FILL_DEFAULT,
    plate_strokecolor = _PLATE_STROKE_DEFAULT,
    plate_strokewidth::Real = 1.2,
    plate_linestyle = :solid,
    plate_corner_radius::Real = 0.14,
    plate_label_fontsize::Real = 12,
    plate_label_color = _PLATE_LABEL_COLOR_DEFAULT,
    label_halo::Union{Symbol, Bool} = :auto,
    label_halo_color = :white,
    label_halo_width::Real = 3.2,
    kwargs...,
)
    base_g_density = g isa MixedGraph ? g.directed : g
    is_dense_plate = (Graphs.ne(base_g_density) / max(1, Graphs.nv(base_g_density))) > 2.5
    resolved_node_gap = node_gap === nothing ? (is_dense_plate ? 2.35 : 1.6) : Float64(node_gap)

    layout_res = hierarchical_plate_layout(
        g,
        groups;
        plate_padding = plate_padding,
        plate_gap = plate_gap,
        group_labels = group_labels,
        layer_gap = layer_gap,
        node_gap = resolved_node_gap,
        global_gap = global_gap,
        orientation = orientation,
    )

    for pl in layout_res.plates
        pts = _rounded_plate_polygon(
            pl.xmin, pl.ymin, pl.xmax, pl.ymax;
            radius = Float64(plate_corner_radius),
        )
        poly!(ax, pts; color = plate_color, strokewidth = 0)
        closed = vcat(pts, [pts[1]])
        lines!(
            ax,
            closed;
            color = plate_strokecolor,
            linewidth = plate_strokewidth,
            linestyle = plate_linestyle,
        )
        if !isempty(pl.label)
            text!(
                ax,
                pl.xmin + 0.12,
                pl.ymax - 0.08;
                text = pl.label,
                align = (:left, :top),
                fontsize = plate_label_fontsize,
                color = plate_label_color,
            )
        end
    end

    plot_kwargs = Dict{Symbol, Any}(kwargs)
    resolved_nlabels = resolve_nlabels(
        labels = labels,
        nlabels = get(plot_kwargs, :nlabels, nothing),
    )
    delete!(plot_kwargs, :nlabels)
    if resolved_nlabels !== nothing
        plot_kwargs[:labels] = resolved_nlabels
    end

    user_padding = get(plot_kwargs, :padding, nothing)
    plot_kwargs[:padding] = user_padding === nothing ? 0.05 : user_padding

    has_custom_routing = any(k -> haskey(plot_kwargs, k),
        (:edge_routing, :waypoints, :straight_edges, :curve_distance))
    auto_routing = has_custom_routing ? Dict{Tuple{Int, Int}, EdgeRoutingSpec}() :
        _hierarchical_edge_routing(g, layout_res.positions, layout_res)
    if !has_custom_routing && !isempty(auto_routing)
        plot_kwargs[:edge_routing] = auto_routing
    end

    outer_labels = resolve_outer_labels(get(plot_kwargs, :label_position, nothing))
    effective_routing = if haskey(plot_kwargs, :edge_routing) && plot_kwargs[:edge_routing] isa AbstractDict
        _merge_edge_routing(plot_kwargs[:edge_routing], get(plot_kwargs, :straight_edges, nothing))
    else
        auto_routing
    end

    if outer_labels && !haskey(plot_kwargs, :nlabels_align)
        plot_kwargs[:nlabels_align] = _hierarchical_label_aligns(g, layout_res, effective_routing)
    end

    use_label_halo = (label_halo === true) || (label_halo === :auto && is_dense_plate)
    orig_nlabels_color = get(plot_kwargs, :nlabels_color, nothing)
    if use_label_halo && outer_labels && resolved_nlabels !== nothing
        # Hide GraphMakie's base label text so our two-pass halo + foreground text
        # renders cleanly with zero double-printing on diagonal alignments.
        plot_kwargs[:nlabels_color] = RGBAf(0f0, 0f0, 0f0, 0f0)
    end
    p = dagplot!(ax, g; layout = layout_res.positions, plot_kwargs...)

    if use_label_halo && outer_labels && resolved_nlabels !== nothing
        h_pos = p[:node_pos][]
        h_align = _plot_attr(p, :nlabels_align, get(plot_kwargs, :nlabels_align, DEFAULT_LABEL_ALIGN))
        h_dist = _plot_attr(p, :nlabels_distance, OUTER_LABEL_DISTANCE)
        h_fs = _plot_attr(p, :nlabels_fontsize, DEFAULT_LABEL_FONTSIZE)
        h_col = something(orig_nlabels_color, OUTER_LABEL_COLOR)
        for i in eachindex(h_pos)
            lbl = i <= length(resolved_nlabels) ? string(resolved_nlabels[i]) : ""
            isempty(lbl) && continue
            al = h_align isa AbstractVector ? h_align[i] : h_align
            d = Float64(h_dist isa AbstractVector ? h_dist[i] : h_dist)
            dx = al[1] === :left ? 1.0 : (al[1] === :right ? -1.0 : 0.0)
            dy = al[2] === :bottom ? 1.0 : (al[2] === :top ? -1.0 : 0.0)
            len = hypot(dx, dy)
            ox = len > 0.0 ? d * dx / len : 0.0
            oy = len > 0.0 ? d * dy / len : 0.0
            col_i = h_col isa AbstractVector ? h_col[i] : h_col
            text!(ax, h_pos[i];
                text = lbl, align = al, offset = (ox, oy),
                fontsize = h_fs, color = label_halo_color,
                strokecolor = label_halo_color, strokewidth = Float64(label_halo_width),
            )
            text!(ax, h_pos[i];
                text = lbl, align = al, offset = (ox, oy),
                fontsize = h_fs, color = col_i,
            )
        end
    end

    extra_pts = Point2f[]
    base_g = g isa MixedGraph ? g.directed : g
    if Graphs.is_directed(base_g) && !isempty(effective_routing)
        wps, _ = _compute_edge_routing(base_g, layout_res.positions; edge_routing = effective_routing, routing = :quadratic)
        for pts in values(wps)
            append!(extra_pts, pts)
        end
    end
    if g isa MixedGraph && num_bidirected_edges(g) > 0
        bi_curv = Float64(get(plot_kwargs, :bidirected_curvature, 0.3))
        for path in compute_all_bidirected_paths(g, layout_res.positions; curvature = bi_curv)
            append!(extra_pts, path)
        end
    end

    resolved_align = _plot_attr(p, :nlabels_align, get(plot_kwargs, :nlabels_align, DEFAULT_LABEL_ALIGN))
    resolved_distance = _plot_attr(p, :nlabels_distance, outer_labels ? OUTER_LABEL_DISTANCE : DEFAULT_LABEL_DISTANCE)
    resolved_fontsize = _plot_attr(p, :nlabels_fontsize, DEFAULT_LABEL_FONTSIZE)
    _tighten_hierarchical_limits!(
        ax,
        g,
        layout_res,
        p,
        resolved_nlabels,
        resolved_align,
        resolved_distance,
        resolved_fontsize,
        extra_pts;
        outer_labels = outer_labels,
        user_padding = user_padding,
    )

    return p
end

_is_selection_node(node::DAGNodeSemantics, query::DAGQuery) =
    (node.id in query.conditioning) ||
    get(node.metadata, :selection, false) === true ||
    get(node.metadata, :selected, false) === true ||
    get(node.metadata, :selection_node, false) === true ||
    get(node.metadata, :node_role, nothing) === :selection ||
    get(node.metadata, :role, nothing) === :selection

function _resolve_state_plate_groups(groups, id_to_idx::Dict{NodeID, Int})
    groups isa AbstractDict || return groups
    mapped = Dict{Int, Any}()
    for (key, val) in groups
        if key isa Integer
            mapped[Int(key)] = val
        elseif key isa NodeID
            haskey(id_to_idx, key) || throw(ArgumentError("Unknown NodeID $(repr(key.value)) in groups"))
            mapped[id_to_idx[key]] = val
        elseif key isa Symbol || key isa AbstractString
            nid = NodeID(string(key))
            haskey(id_to_idx, nid) || throw(ArgumentError("Unknown node $(repr(key)) in groups"))
            mapped[id_to_idx[nid]] = val
        else
            throw(ArgumentError(
                "group Dict keys for DAGState must be vertex Int, NodeID, Symbol, or String; got $(typeof(key))",
            ))
        end
    end
    return mapped
end

function _state_hierarchical_inputs(state::DAGState, groups, kwargs)
    (; graph, id_to_idx) = derive_graph(state)
    ids = state.semantics.order
    query = state.query
    intervened = Set(query.intervention_preview)
    if !isempty(intervened)
        graph = do_surgery(graph, [id_to_idx[id] for id in intervened])
    end
    bidirected = [
        (id_to_idx[edge.src], id_to_idx[edge.dst]) for edge in state.semantics.edges
        if edge.edge_type === Bidirected && edge.src ∉ intervened && edge.dst ∉ intervened
    ]
    plot_graph = isempty(bidirected) ? graph : MixedGraph(graph, bidirected)
    mapped_groups = _resolve_state_plate_groups(groups, id_to_idx)

    nodes = [state.semantics.nodes[id] for id in ids]
    base_types = NodeType[_state_node_type(node, query) for node in nodes]
    styling = apply_node_type_styling(base_types)

    colors = Any[styling.colors...]
    markers = Any[styling.markers...]
    strokecolors = Any[styling.strokecolors...]
    strokewidths = Float64[styling.strokewidths...]
    label_colors = Any[styling.label_colors...]

    for (i, node) in enumerate(nodes)
        representation = get(node.metadata, :value_representation, nothing)
        if representation isa Symbol
            markers[i] = marker_for_value_representation(representation)
        end
        if _is_selection_node(node, query)
            if !(representation isa Symbol)
                markers[i] = :rect
            end
            strokewidths[i] = max(strokewidths[i], 2.2)
            if base_types[i] === Observed
                colors[i] = "#fef3c7"
                strokecolors[i] = "#1e293b"
                label_colors[i] = COLOR_ROLE_LABEL
            end
        end
    end

    role_styling = resolve_color_by(; color_by = get(kwargs, :color_by, nothing)) === nothing
    kw = Dict{Symbol, Any}(pairs(kwargs))
    if !haskey(kw, :labels) && !haskey(kw, :nlabels)
        kw[:labels] = [node.label for node in nodes]
    end
    if role_styling
        get!(kw, :node_color, colors)
        get!(kw, :node_strokecolor, strokecolors)
        get!(kw, :node_strokewidth, strokewidths)
        if get(kw, :label_position, DEFAULT_LABEL_POSITION) === :inner
            get!(kw, :nlabels_color, label_colors)
        end
    end
    get!(kw, :node_marker, markers)
    if !haskey(kw, :exposure)
        exp_idx = _plot_query_endpoint(query.exposure, id_to_idx)
        exp_idx !== nothing && (kw[:exposure] = exp_idx)
    end
    if !haskey(kw, :outcome)
        out_idx = _plot_query_endpoint(query.outcome, id_to_idx)
        out_idx !== nothing && (kw[:outcome] = out_idx)
    end
    if !haskey(kw, :adjustment)
        kw[:adjustment] = Set(id_to_idx[id] for id in query.conditioning)
    end

    return plot_graph, mapped_groups, kw
end

"""
    dagplot_hierarchical(state::DAGState, groups; figure_size=(680, 460), kwargs...)
        -> (fig, ax, p)

Plot a [`DAGState`](@ref) (for example from `@dag` or `from_dagitty`) using
[`hierarchical_plate_layout`](@ref). Extracts the directed graph, bidirected
edges, node labels, role/type styling (including latent and selection nodes), and
query roles while laying out nested plates rather than `state.layout`.

`groups` may be a vertex-aligned `AbstractVector` or an `AbstractDict` keyed by
vertex index, `NodeID`, `Symbol`, or node ID `String`.
"""
function dagplot_hierarchical(
    state::DAGState,
    groups;
    figure_size::Tuple{Int, Int} = (680, 460),
    kwargs...,
)
    fig = Figure(size = figure_size)
    ax = Axis(fig[1, 1])
    p = dagplot_hierarchical!(ax, state, groups; kwargs...)
    return fig, ax, p
end

"""
    dagplot_hierarchical!(ax, state::DAGState, groups; kwargs...)

Plot a [`DAGState`](@ref) as a hierarchical plate diagram into an existing `Axis`.
"""
function dagplot_hierarchical!(
    ax,
    state::DAGState,
    groups;
    kwargs...,
)
    plot_graph, mapped_groups, kw = _state_hierarchical_inputs(state, groups, kwargs)
    return dagplot_hierarchical!(ax, plot_graph, mapped_groups; kw...)
end
