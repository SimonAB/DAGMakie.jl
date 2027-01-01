# SPDX-License-Identifier: MIT

"""Feedback-edge geometry and overlay helpers for cyclic layouts."""

"""
    compute_feedback_geometry(edge_pairs, positions, node_markers, node_sizes, waypoints, to_px;
        arrow_size=8, arrow_shift=:end, arrow_marker=Arrow)

Compute boundary-aware paths and arrowheads for curved directed feedback edges.
"""
function compute_feedback_geometry(
    edge_pairs::Vector{Tuple{Int, Int}},
    positions::AbstractVector,
    node_markers,
    node_sizes,
    waypoints::AbstractVector,
    to_px;
    arrow_size = 8,
    arrow_shift = :end,
    arrow_marker = Arrow,
)
    @assert length(waypoints) == length(edge_pairs) "Waypoint vector must match the number of feedback edges."

    paths = Vector{Vector{Point2f}}()
    arrow_positions = Point2f[]
    arrow_rotations = Float64[]
    arrow_sizes = Float64[]
    boundary_points = Point2f[]

    for (index, (source, destination)) in enumerate(edge_pairs)
        raw_path = _feedback_curve_path(
            Point2f(positions[source]),
            Point2f(positions[destination]),
            waypoints[index],
        )
        # Normalise to a scalar extent: General GraphMakie 0.6.6 multiplies
        # sizes directly; `(width, height)` ovals need `maximum` first (fork
        # already does this inside `distance_between_markers`).
        start_distance = distance_between_markers(
            _attribute_value(node_markers, source),
            _marker_extent_px(_attribute_value(node_sizes, source)),
            :circle,
            0,
        )
        arrow_size_value = Float64(_attribute_value(arrow_size, index))
        end_distance = distance_between_markers(
            _attribute_value(node_markers, destination),
            _marker_extent_px(_attribute_value(node_sizes, destination)),
            _attribute_value(arrow_marker, index),
            arrow_size_value,
        )

        trimmed_path = trim_polyline_to_pixel_circles(
            raw_path,
            Point2f(positions[source]),
            start_distance,
            Point2f(positions[destination]),
            end_distance,
            to_px,
        )
        if length(trimmed_path) < 2
            trimmed_path = raw_path
        end

        push!(paths, trimmed_path)
        append!(boundary_points, trimmed_path)

        arrow_position, arrow_rotation = _feedback_arrow_pose(
            trimmed_path,
            to_px,
            _attribute_value(arrow_shift, index),
        )
        push!(arrow_positions, arrow_position)
        push!(arrow_rotations, arrow_rotation)
        push!(arrow_sizes, arrow_size_value)
    end

    return (
        paths = paths,
        arrow_positions = arrow_positions,
        arrow_rotations = arrow_rotations,
        arrow_sizes = arrow_sizes,
        boundary_points = boundary_points,
    )
end

function _plot_directed_overlay!(
    ax,
    edge_pairs::Vector{Tuple{Int, Int}},
    positions::Vector{Point2f};
    node_sizes,
    node_markers,
    edge_colours,
    edge_widths,
    edge_linestyles,
    arrow_sizes,
    arrow_shifts,
    arrow_markers = nothing,
    cut_mark = nothing,
    waypoints,
    to_px,
)
    isempty(edge_pairs) && return Point2f[]

    resolved_arrow_markers = something(arrow_markers, Arrow)
    geometry = compute_feedback_geometry(
        edge_pairs,
        positions,
        node_markers,
        node_sizes,
        waypoints,
        to_px;
        arrow_size = arrow_sizes,
        arrow_shift = arrow_shifts,
        arrow_marker = resolved_arrow_markers,
    )

    for (index, path) in enumerate(geometry.paths)
        lines!(ax, path;
            color = edge_colours[index],
            linewidth = edge_widths[index],
            linestyle = edge_linestyles[index],
        )
    end

    # Keep edge indices aligned with per-edge colours and terminal markers.
    visible = Int[]
    cuts = Point2f[]
    for (i, path) in enumerate(geometry.paths)
        span = polyline_length_px(path, to_px)
        span <= 1e-6 && continue
        if cut_mark !== nothing
            # Removed edges are straight. Centre the cross on the trimmed shaft
            # and omit the head if it would obscure the cross on a short edge.
            mid = Point2f((first(path) + last(path)) / 2)
            push!(cuts, mid)
            separation = norm(to_px(geometry.arrow_positions[i]) - to_px(mid))
            separation < (cut_mark.size + geometry.arrow_sizes[i]) / 2 && continue
        end
        push!(visible, i)
    end
    if !isempty(visible)
        markers = resolved_arrow_markers isa AbstractVector ?
            resolved_arrow_markers[visible] : resolved_arrow_markers
        scatter!(ax, geometry.arrow_positions[visible];
            marker = markers,
            markersize = geometry.arrow_sizes[visible],
            color = edge_colours[visible],
            rotation = geometry.arrow_rotations[visible],
            markerspace = :pixel,
        )
    end

    if !isempty(cuts)
        scatter!(ax, cuts; marker = :xcross, markersize = cut_mark.size,
            color = cut_mark.color, markerspace = :pixel)
    end
    return geometry.boundary_points
end

function _feedback_curve_path(p1::Point2f, p2::Point2f, waypoints::AbstractVector)
    control_points = Point2f.(waypoints)
    if isempty(control_points)
        return Point2f[p1, p2]
    elseif length(control_points) == 1
        midpoint = (p1 + p2) / 2
        control = 2f0 * control_points[1] - midpoint
        return _quadratic_bezier_path(p1, control, p2)
    end

    return _chaikin_smooth_path(vcat(Point2f[p1], control_points, Point2f[p2]))
end

function _quadratic_bezier_path(p1::Point2f, control::Point2f, p2::Point2f; n_points::Int = 32)
    path = Vector{Point2f}(undef, n_points)
    for index in 1:n_points
        t = Float32((index - 1) / (n_points - 1))
        path[index] = (1 - t)^2 * p1 + 2f0 * (1 - t) * t * control + t^2 * p2
    end
    return path
end

function _chaikin_smooth_path(points::Vector{Point2f}; refinements::Int = 2)
    smoothed = copy(points)
    for _ in 1:refinements
        next_points = Point2f[first(smoothed)]
        for index in 1:(length(smoothed) - 1)
            p1 = smoothed[index]
            p2 = smoothed[index + 1]
            push!(next_points, 0.75f0 * p1 + 0.25f0 * p2)
            push!(next_points, 0.25f0 * p1 + 0.75f0 * p2)
        end
        push!(next_points, last(smoothed))
        smoothed = next_points
    end
    return smoothed
end

function _feedback_arrow_pose(path::AbstractVector, to_px, arrow_shift)
    if length(path) < 2
        return Point2f(path[1]), 0.0
    elseif arrow_shift === :end
        return last(path), _polyline_rotation(path, to_px; from_start = false, reverse_direction = false)
    end

    total_length = polyline_length_px(path, to_px)
    distance_px = clamp(Float64(arrow_shift), 0.0, 1.0) * total_length
    position = polyline_point_at_distance(path, distance_px, to_px; from_start = true)
    rotation = _polyline_rotation_at_distance(path, distance_px, to_px)
    return position, rotation
end

function _polyline_rotation_at_distance(path::AbstractVector, distance_px::Real, to_px)
    ordered_points = Point2f.(path)
    target = clamp(Float64(distance_px), 0.0, polyline_length_px(ordered_points, to_px))
    traversed = 0.0

    for index in 1:(length(ordered_points) - 1)
        p1 = ordered_points[index]
        p2 = ordered_points[index + 1]
        tangent_px = to_px(p2) - to_px(p1)
        segment_length_px = norm(tangent_px)
        if segment_length_px <= 1e-6
            continue
        end

        if traversed + segment_length_px >= target
            return atan(tangent_px[2], tangent_px[1])
        end

        traversed += segment_length_px
    end

    return _polyline_rotation(ordered_points, to_px; from_start = false, reverse_direction = false)
end

function _overlay_values(override, edge_pairs, edge_lookup, base_values)
    if override === nothing
        return [base_values[edge_lookup[edge]] for edge in edge_pairs]
    end

    return _fill_attribute(override, length(edge_pairs))
end

function _apply_data_limits!(
    ax,
    positions::AbstractVector,
    extra_points::AbstractVector;
    padding::Real = 0.15,
)
    isempty(positions) && return ax
    pts = Point2f[Point2f(p) for p in positions]
    append!(pts, Point2f(p) for p in extra_points)
    xs = [Float64(p[1]) for p in pts]
    ys = [Float64(p[2]) for p in pts]
    x_min, x_max = extrema(xs)
    y_min, y_max = extrema(ys)
    x_range = max(x_max - x_min, 1e-3)
    y_range = max(y_max - y_min, 1e-3)
    # Match DataAspect-friendly padding used by compute_padded_limits.
    min_aspect = 0.35
    x_pad = max(Float64(padding) * x_range, 0.05 * x_range, 0.15)
    y_pad = max(Float64(padding) * y_range, 0.05 * y_range, 0.15)
    x_span = x_range + 2 * x_pad
    y_span = y_range + 2 * y_pad
    if y_span < min_aspect * x_span
        y_pad = max(y_pad, 0.5 * (min_aspect * x_span - y_range))
    end
    if x_span < min_aspect * y_span
        x_pad = max(x_pad, 0.5 * (min_aspect * y_span - x_range))
    end
    xlims!(ax, x_min - x_pad, x_max + x_pad)
    ylims!(ax, y_min - y_pad, y_max + y_pad)
    return ax
end

"""Estimate axis plotting area in pixels (for pre-`graphplot!` label bounds)."""
function _estimate_axis_pixel_size(ax)
    viewport = ax.scene.viewport[]
    w = Float64(viewport.widths[1])
    h = Float64(viewport.widths[2])
    (w > 1 && h > 1) && return (w, h)
    return (600.0, 400.0)
end

"""Active plot pixels under `DataAspect` (letterboxing shrinks the data region)."""
function _effective_plot_pixel_size(ax, xlim, ylim)
    px_w, px_h = _estimate_axis_pixel_size(ax)
    x_span = max(Float64(xlim[2] - xlim[1]), 1e-3)
    y_span = max(Float64(ylim[2] - ylim[1]), 1e-3)
    data_aspect = x_span / y_span
    view_aspect = px_w / max(px_h, 1.0)
    if data_aspect > view_aspect
        return px_w, px_w / data_aspect
    else
        return px_h * data_aspect, px_h
    end
end

function _label_align_for_index(aligns, i::Int)
    aligns isa Tuple && return aligns
    return aligns[i]
end

"""Extra horizontal data margin for outer labels on a side column."""
function _side_label_margin_data(
    positions,
    labels,
    aligns,
    distance,
    fontsize,
    x_span::Float64,
    px_width::Float64;
    side::Symbol,
)
    px_width <= 1 && return 0.35
    xs = [Float64(pos[1]) for pos in positions]
    edge_x = side === :left ? minimum(xs) : maximum(xs)
    data_per_px = x_span / px_width
    max_px = 0.0
    for (i, label) in enumerate(labels)
        ext = estimate_label_extent(
            label,
            _label_align_for_index(aligns, i),
            fontsize,
            distance,
        )
        # Account for both extreme-column nodes and inward nodes whose long outer
        # label extends past the extreme column.
        if side === :left
            overhang_px = max(0.0, abs(ext.dx_min) - max(0.0, xs[i] - edge_x) / max(data_per_px, 1e-6))
            max_px = max(max_px, overhang_px)
        else
            overhang_px = max(0.0, abs(ext.dx_max) - max(0.0, edge_x - xs[i]) / max(data_per_px, 1e-6))
            max_px = max(max_px, overhang_px)
        end
    end
    max_px *= 1.55
    denom = max(px_width - 2 * max_px, 0.2 * px_width)
    return max_px * (x_span / denom)
end

"""
Apply axis limits before `graphplot!`: label-aware when `outer_labels` and `nlabels` are set.
"""
function _apply_plot_limits!(
    ax,
    positions::AbstractVector,
    extra_points::AbstractVector;
    outer_labels::Bool,
    nlabels,
    nlabels_align,
    nlabels_distance,
    nlabels_fontsize,
    padding::Real,
    node_sizes,
)
    if outer_labels && nlabels !== nothing && !isempty(nlabels)
        xlim, ylim = compute_padded_limits(
            positions,
            nlabels,
            nlabels_align,
            nlabels_distance,
            nlabels_fontsize;
            padding = Float64(padding),
            pixel_size = _estimate_axis_pixel_size(ax),
            extra_points = extra_points,
            node_sizes = node_sizes,
        )
        xlims!(ax, xlim...)
        ylims!(ax, ylim...)
    else
        _apply_data_limits!(ax, positions, extra_points; padding = padding)
    end
    return ax
end

"""Refine limits after `graphplot!` so outer labels are not clipped (DataAspect feedback)."""
function _refine_outer_label_limits!(
    ax,
    plot,
    positions::AbstractVector,
    extra_points::AbstractVector;
    nlabels,
    nlabels_align,
    nlabels_distance,
    nlabels_fontsize,
    padding::Real,
    node_sizes,
)
    isempty(positions) && return ax
    xlim = (0.0, 1.0)
    ylim = (0.0, 1.0)
    for _ in 1:4
        px_w, px_h = _effective_plot_pixel_size(ax, xlim, ylim)
        xlim, ylim = compute_padded_limits(
            positions,
            nlabels,
            nlabels_align,
            nlabels_distance,
            nlabels_fontsize;
            padding = Float64(padding),
            to_px = _plot_to_px(plot),
            pixel_size = (px_w, px_h),
            extra_points = extra_points,
            node_sizes = node_sizes,
        )
        xlims!(ax, xlim...)
        ylims!(ax, ylim...)
    end
    px_w, _ = _effective_plot_pixel_size(ax, xlim, ylim)
    x_span = Float64(xlim[2] - xlim[1])
    left = _side_label_margin_data(
        positions, nlabels, nlabels_align, nlabels_distance, nlabels_fontsize,
        x_span, px_w; side = :left,
    )
    right = _side_label_margin_data(
        positions, nlabels, nlabels_align, nlabels_distance, nlabels_fontsize,
        x_span, px_w; side = :right,
    )
    extra = max(left, right, 0.30)
    xlims!(ax, xlim[1] - extra, xlim[2] + extra)
    ylims!(ax, ylim...)
    return ax
end

function _extra_bound_points(edge_waypoints::Dict{Tuple{Int, Int}, Vector{Point2f}})
    points = Point2f[]
    for waypoint_set in values(edge_waypoints)
        append!(points, waypoint_set)
    end
    return points
end
