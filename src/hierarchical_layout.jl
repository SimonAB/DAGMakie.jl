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

    n = Graphs.nv(g)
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
            g;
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
            g, verts;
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
            g,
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
    node_gap::Real = 1.6,
    global_gap::Real = 1.2,
    orientation::Symbol = :lr,
    plate_color = _PLATE_FILL_DEFAULT,
    plate_strokecolor = _PLATE_STROKE_DEFAULT,
    plate_strokewidth::Real = 1.2,
    plate_linestyle = :solid,
    plate_corner_radius::Real = 0.14,
    plate_label_fontsize::Real = 12,
    plate_label_color = _PLATE_LABEL_COLOR_DEFAULT,
    kwargs...,
)
    layout_res = hierarchical_plate_layout(
        g,
        groups;
        plate_padding = plate_padding,
        plate_gap = plate_gap,
        group_labels = group_labels,
        layer_gap = layer_gap,
        node_gap = node_gap,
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
    if labels !== nothing
        plot_kwargs[:labels] = labels
    end
    p = dagplot!(ax, g; layout = layout_res.positions, plot_kwargs...)

    if !isempty(layout_res.plates)
        cur_limits = ax.limits[]
        cur_xlim = cur_limits[1]
        cur_ylim = cur_limits[2]
        plate_xmin = minimum(pl.xmin for pl in layout_res.plates) - 0.15
        plate_xmax = maximum(pl.xmax for pl in layout_res.plates) + 0.15
        plate_ymin = minimum(pl.ymin for pl in layout_res.plates) - 0.15
        plate_ymax = maximum(pl.ymax for pl in layout_res.plates) + 0.15
        new_xmin = cur_xlim === nothing ? plate_xmin : min(Float64(cur_xlim[1]), plate_xmin)
        new_xmax = cur_xlim === nothing ? plate_xmax : max(Float64(cur_xlim[2]), plate_xmax)
        new_ymin = cur_ylim === nothing ? plate_ymin : min(Float64(cur_ylim[1]), plate_ymin)
        new_ymax = cur_ylim === nothing ? plate_ymax : max(Float64(cur_ylim[2]), plate_ymax)
        xlims!(ax, new_xmin, new_xmax)
        ylims!(ax, new_ymin, new_ymax)
    end

    return p
end
