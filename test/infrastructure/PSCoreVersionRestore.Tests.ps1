# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

Describe 'Git-derived version during restore' {
    BeforeAll {
        . "$PSScriptRoot/../../tools/buildCommon/startNativeExecution.ps1"
        $script:propsPath = [System.Security.SecurityElement]::Escape((Resolve-Path "$PSScriptRoot/../../PowerShell.Common.props").Path)
    }

    BeforeEach {
        $repoPath = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $null = New-Item -ItemType Directory -Path $repoPath
        $projectPath = Join-Path $repoPath 'Version.proj'
        @"
<Project>
  <PropertyGroup><Version>1.0.0</Version><PackageVersion>1.0.0</PackageVersion></PropertyGroup>
  <Import Project="$($script:propsPath)" />
  <Target Name="_GenerateRestoreProjectSpec">
    <Message Importance="high" Text="PackageVersion=`$(PackageVersion)" />
  </Target>
  <Target Name="BeforeBuild" />
  <Target Name="GenerateNuspec" />
</Project>
"@ | Set-Content $projectPath
        Start-NativeExecution { git -C $repoPath init --quiet }
        Start-NativeExecution { git -C $repoPath -c user.name=Test -c user.email=test@example.com commit --quiet --allow-empty -m Initial }
    }

    It 'restores without a reachable tag but still rejects builds and packs' {
        $restoreOutput = Start-NativeExecution { dotnet msbuild $projectPath -nologo -verbosity:minimal -target:_GenerateRestoreProjectSpec }
        $restoreOutput.Trim() | Should -Contain 'PackageVersion=1.0.0'

        foreach ($target in 'BeforeBuild', 'GenerateNuspec') {
            $null = Start-NativeExecution -IgnoreExitcode { dotnet msbuild $projectPath -nologo -verbosity:quiet "-target:$target" 2>&1 }
            $LASTEXITCODE | Should -Not -Be 0
        }
    }

    It 'uses the tag-derived version during restore' {
        Start-NativeExecution { git -C $repoPath -c user.name=Test -c user.email=test@example.com tag -a v7.5.0 -m Release }
        $restoreOutput = Start-NativeExecution { dotnet msbuild $projectPath -nologo -verbosity:minimal -target:_GenerateRestoreProjectSpec }
        $restoreOutput.Trim() | Should -Contain 'PackageVersion=7.5.0'
        Start-NativeExecution { git -C $repoPath -c user.name=Test -c user.email=test@example.com commit --quiet --allow-empty -m Next }

        $restoreOutput = Start-NativeExecution { dotnet msbuild $projectPath -nologo -verbosity:minimal -target:_GenerateRestoreProjectSpec }
        $restoreOutput.Trim() | Should -Contain 'PackageVersion=7.5.0'
        Start-NativeExecution { dotnet msbuild $projectPath -nologo -verbosity:quiet -target:BeforeBuild }
    }
}

Describe 'Graphical host cross-targeting' {
    BeforeAll {
        . "$PSScriptRoot/../../tools/buildCommon/startNativeExecution.ps1"
        $script:projectPath = "$PSScriptRoot/../../src/Microsoft.Management.UI.Internal/Microsoft.PowerShell.GraphicalHost.csproj"
    }

    It 'enables Windows targeting by default and respects an explicit override' {
        $defaultValue = Start-NativeExecution { dotnet msbuild $script:projectPath -nologo -getProperty:EnableWindowsTargeting }
        $defaultValue.Trim() | Should -BeExactly 'true'
        $overrideValue = Start-NativeExecution { dotnet msbuild $script:projectPath -nologo -getProperty:EnableWindowsTargeting -property:EnableWindowsTargeting=false }
        $overrideValue.Trim() | Should -BeExactly 'false'
    }
}
