# SPDX-License-Identifier: MIT
module DAGMakieCairoMakieExt

using DAGMakie: DAGMakie, DAGState, dagplot
import CairoMakie

function DAGMakie._studio_export(::Val{:cairo}, state::DAGState, format::Symbol)
    format in (:svg, :pdf) || throw(ArgumentError("Choose SVG or PDF."))
    return mktempdir() do directory
        path = joinpath(directory, "dag." * string(format))
        figure, _, _ = dagplot(state)
        CairoMakie.save(path, figure; backend=CairoMakie)
        return read(path)
    end
end

end
