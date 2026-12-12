$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    if (!(Test-Path work)) {
        vlib work
        if ($LASTEXITCODE) { throw 'vlib failed' }
    }
    vlog -vlog01compat rtl/core/*.v rtl/peripheral/*.v rtl/*.v tb/*.v
    if ($LASTEXITCODE) { throw 'vlog failed' }
    foreach ($test in (Get-ChildItem tb/tb_*.v).BaseName) {
        $lines = vsim -c $test -do 'run -all; quit -f' -l "$test.log"
        $expected = if ($test -eq 'tb_reaction_peripheral') {
            'peripheral test end'
        } else { "PASS $test" }
        if ($LASTEXITCODE -or ($lines -match 'FAIL|\*\* (Error|Fatal)') -or
            !($lines -match $expected) -or !($lines -match '\$finish')) {
            $lines | Select-Object -Last 20
            throw "FAIL $test"
        }
        Write-Output "PASS $test"
    }
} finally {
    Pop-Location
}
