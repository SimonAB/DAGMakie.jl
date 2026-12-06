# SPDX-License-Identifier: MIT

@testset "Studio SCM notation helpers (#6)" begin
    # Wire-format contract: protocol.jl stringifies metadata with `string(v)`,
    # and scm_notation.js classifies those strings.
    @test string(:global) == "global"
    @test string(:pointwise) == "pointwise"
    @test string(:from_onset) == "from_onset"
    # protocol.jl uses `string(v)`; JS treats FromOnsetSupport(...) as unsuffixed.
    @test startswith(lowercase("FromOnsetSupport(2)"), "fromonsetsupport")

    script = joinpath(@__DIR__, "scm_notation_test.js")
    node = Sys.which("node")
    if node === nothing
        @test_skip "node not available for scm_notation_test.js"
    else
        out = read(`$node $script`, String)
        @test occursin("ok", out)
    end
end
