#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 2 ]; then
    printf 'Usage: %s LOCAL_UNITY_MANAGED_DIRECTORY OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi
source_dir=$(cd -- "$(dirname -- "$0")" && pwd)
managed=$(realpath -- "$1")
mkdir -p -- "$2"
output=$(realpath -- "$2")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cp -- "$source_dir/SilksongQuickMap.cs" "$work/"
cat > "$work/SilksongQuickMap.csproj" <<'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>netstandard2.0</TargetFramework>
    <LangVersion>9.0</LangVersion>
    <DisableImplicitFrameworkReferences>true</DisableImplicitFrameworkReferences>
    <NoStdLib>true</NoStdLib>
    <DebugType>none</DebugType>
    <DebugSymbols>false</DebugSymbols>
  </PropertyGroup>
  <ItemGroup>
    <Reference Include="netstandard"><HintPath>$(UnityRef)/netstandard.dll</HintPath><Private>false</Private></Reference>
    <Reference Include="mscorlib"><HintPath>$(UnityRef)/mscorlib.dll</HintPath><Private>false</Private></Reference>
    <Reference Include="UnityEngine.CoreModule"><HintPath>$(UnityRef)/UnityEngine.CoreModule.dll</HintPath><Private>false</Private></Reference>
  </ItemGroup>
</Project>
EOF
"${DOTNET:-dotnet}" build "$work/SilksongQuickMap.csproj" -c Release -p:UnityRef="$managed" -o "$work/out"
install -m 644 "$work/out/SilksongQuickMap.dll" "$output/SilksongQuickMap.dll"
