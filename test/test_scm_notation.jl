# SPDX-License-Identifier: MIT

@testset "Studio SCM notation helpers (#6)" begin
    script = joinpath(@__DIR__, "scm_notation_test.js")
    node = Sys.which("node")
    if node === nothing
        @test_skip "node not available for scm_notation_test.js"
    else
        out = read(`$node $script`, String)
        @test occursin("ok", out)
    end
end
