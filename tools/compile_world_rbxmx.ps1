# ==============================================================================
# CAZADORES ANDINOS — Compilador Estático de Escenario Piloto (Fase 2)
# Archivo: tools/compile_world_rbxmx.ps1
# Propósito:
#   Genera los activos estáticos (.rbxmx v4) del escenario piloto (200x200 studs)
#   visibles directamente en Modo Edición de Roblox Studio:
#     - assets/lighting/{Atmosphere,ColorCorrection,Bloom,DepthOfField,Sky}.rbxmx
#     - assets/world/PlazaColonial.rbxmx
#     - assets/world/FachadaIglesia.rbxmx
#     - assets/world/FachadasLaterales.rbxmx
# ==============================================================================

$ErrorActionPreference = "Stop"
$inv = [System.Globalization.CultureInfo]::InvariantCulture

$repoRoot = Split-Path -Parent $PSScriptRoot
$worldDir = Join-Path $repoRoot "assets\world"
$lightDir = Join-Path $repoRoot "assets\lighting"

New-Item -ItemType Directory -Force -Path $worldDir | Out-Null
New-Item -ItemType Directory -Force -Path $lightDir | Out-Null

$matMap = @{
    "Plastic"       = 256
    "SmoothPlastic" = 272
    "Neon"          = 288
    "Wood"          = 512
    "WoodPlanks"    = 528
    "Slate"         = 800
    "Concrete"      = 816
    "Granite"       = 832
    "Marble"        = 848
    "Cobblestone"   = 864
    "Basalt"        = 880
    "Brick"         = 896
    "CorrodedMetal" = 1040
    "Foil"          = 1072
    "Metal"         = 1088
    "Grass"         = 1280
    "Sandstone"     = 1312
    "Glass"         = 1568
    "Fabric"        = 1584
}

$script:refCounter = 1000
$script:partCounts = @{}
$script:currentModelKey = ""

function F([double]$v) {
    return [string]::Format($inv, "{0:0.####}", $v)
}

function F6([double]$v) {
    return [string]::Format($inv, "{0:0.######}", $v)
}

function ColorXml([string]$propName, [int]$r, [int]$g, [int]$b) {
    $rf = F ($r / 255.0)
    $gf = F ($g / 255.0)
    $bf = F ($b / 255.0)
    return "<Color3 name=""$propName""><R>$rf</R><G>$gf</G><B>$bf</B></Color3>"
}

function Next-Ref([string]$prefix = "RBX") {
    $script:refCounter++
    return "${prefix}_$($script:refCounter)"
}

function New-XmlBuilder {
    $sb = [System.Text.StringBuilder]::new(524288)
    [void]$sb.AppendLine('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">')
    [void]$sb.AppendLine('	<Meta name="ExplicitAutoJoints">true</Meta>')
    return $sb
}

function Save-XmlBuilder([System.Text.StringBuilder]$sb, [string]$outPath) {
    [void]$sb.AppendLine('</roblox>')
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($outPath, $sb.ToString(), $utf8NoBom)
    $kb = [Math]::Round(([System.IO.FileInfo]::new($outPath).Length / 1024.0), 1)
    Write-Host "[OK] Generado: $outPath ($kb KB)"
}

function Open-RootModel([System.Text.StringBuilder]$sb, [string]$modelName, [string]$primaryRef) {
    $script:currentModelKey = $modelName
    $script:partCounts[$modelName] = 0
    $mRef = Next-Ref "RBX_MODEL"
    [void]$sb.AppendLine("	<Item class=""Model"" referent=""$mRef"">")
    [void]$sb.AppendLine("		<Properties>")
    [void]$sb.AppendLine("			<string name=""Name"">$modelName</string>")
    [void]$sb.AppendLine("			<Ref name=""PrimaryPart"">$primaryRef</Ref>")
    [void]$sb.AppendLine("		</Properties>")
}

function Close-RootModel([System.Text.StringBuilder]$sb) {
    [void]$sb.AppendLine("	</Item>")
}

function Open-SubFolder([System.Text.StringBuilder]$sb, [string]$name) {
    $fRef = Next-Ref "RBX_FLD"
    [void]$sb.AppendLine("		<Item class=""Folder"" referent=""$fRef"">")
    [void]$sb.AppendLine("			<Properties><string name=""Name"">$name</string></Properties>")
}

function Close-SubFolder([System.Text.StringBuilder]$sb) {
    [void]$sb.AppendLine("		</Item>")
}

function Write-CFrame([System.Text.StringBuilder]$sb, [double]$x, [double]$y, [double]$z, [double]$rx, [double]$ry, [double]$rz, [string]$indent) {
    # Matriz R = Ry(ry) * Rx(rx) * Rz(rz)
    $ax = $rx * [Math]::PI / 180.0
    $ay = $ry * [Math]::PI / 180.0
    $az = $rz * [Math]::PI / 180.0

    $cx = [Math]::Cos($ax); $sx = [Math]::Sin($ax)
    $cy = [Math]::Cos($ay); $sy = [Math]::Sin($ay)
    $cz = [Math]::Cos($az); $sz = [Math]::Sin($az)

    $r00 = $cy * $cz + $sy * $sx * $sz
    $r01 = -$cy * $sz + $sy * $sx * $cz
    $r02 = $sy * $cx

    $r10 = $cx * $sz
    $r11 = $cx * $cz
    $r12 = -$sx

    $r20 = -$sy * $cz + $cy * $sx * $sz
    $r21 = $sy * $sz + $cy * $sx * $cz
    $r22 = $cy * $cx

    [void]$sb.AppendLine("$indent<CoordinateFrame name=""CFrame"">")
    [void]$sb.AppendLine("$indent	<X>$(F $x)</X><Y>$(F $y)</Y><Z>$(F $z)</Z>")
    [void]$sb.AppendLine("$indent	<R00>$(F6 $r00)</R00><R01>$(F6 $r01)</R01><R02>$(F6 $r02)</R02>")
    [void]$sb.AppendLine("$indent	<R10>$(F6 $r10)</R10><R11>$(F6 $r11)</R11><R12>$(F6 $r12)</R12>")
    [void]$sb.AppendLine("$indent	<R20>$(F6 $r20)</R20><R21>$(F6 $r21)</R21><R22>$(F6 $r22)</R22>")
    [void]$sb.AppendLine("$indent</CoordinateFrame>")
}

function Add-Box {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$name,
        [double]$x, [double]$y, [double]$z,
        [double]$sx, [double]$sy, [double]$sz,
        [string]$mat = "Slate",
        [int]$r = 128, [int]$g = 128, [int]$b = 128,
        [bool]$collide = $true,
        [double]$trans = 0.0,
        [double]$reflect = 0.0,
        [double]$rx = 0.0, [double]$ry = 0.0, [double]$rz = 0.0,
        [string]$customRef = "",
        [scriptblock]$children = $null
    )
    $script:partCounts[$script:currentModelKey]++
    $ref = if ($customRef) { $customRef } else { Next-Ref "RBX_P" }
    $matCode = if ($matMap.ContainsKey($mat)) { $matMap[$mat] } else { 800 }
    $colStr = $collide.ToString().ToLowerInvariant()

    [void]$sb.AppendLine("			<Item class=""Part"" referent=""$ref"">")
    [void]$sb.AppendLine("				<Properties>")
    [void]$sb.AppendLine("					<string name=""Name"">$name</string>")
    [void]$sb.AppendLine("					<bool name=""Anchored"">true</bool>")
    [void]$sb.AppendLine("					<bool name=""CanCollide"">$colStr</bool>")
    [void]$sb.AppendLine("					<float name=""Transparency"">$(F $trans)</float>")
    if ($reflect -gt 0.0) {
        [void]$sb.AppendLine("					<float name=""Reflectance"">$(F $reflect)</float>")
    }
    [void]$sb.AppendLine("					<token name=""Material"">$matCode</token>")
    [void]$sb.AppendLine("					$(ColorXml 'Color' $r $g $b)")
    Write-CFrame $sb $x $y $z $rx $ry $rz "					"
    [void]$sb.AppendLine("					<Vector3 name=""size""><X>$(F $sx)</X><Y>$(F $sy)</Y><Z>$(F $sz)</Z></Vector3>")
    [void]$sb.AppendLine("				</Properties>")
    if ($children) { & $children $sb }
    [void]$sb.AppendLine("			</Item>")
}

function Add-Cyl {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$name,
        [double]$x, [double]$y, [double]$z,
        [double]$diam, [double]$height,
        [string]$mat = "Slate",
        [int]$r = 128, [int]$g = 128, [int]$b = 128,
        [bool]$collide = $true,
        [string]$axis = "Y",
        [double]$trans = 0.0,
        [scriptblock]$children = $null
    )
    $script:partCounts[$script:currentModelKey]++
    $ref = Next-Ref "RBX_C"
    $matCode = if ($matMap.ContainsKey($mat)) { $matMap[$mat] } else { 800 }
    $colStr = $collide.ToString().ToLowerInvariant()

    $rx = 0.0; $ry = 0.0; $rz = 0.0
    if ($axis -eq "Y") { $rz = 90.0 }
    elseif ($axis -eq "Z") { $ry = 90.0 }

    [void]$sb.AppendLine("			<Item class=""Part"" referent=""$ref"">")
    [void]$sb.AppendLine("				<Properties>")
    [void]$sb.AppendLine("					<string name=""Name"">$name</string>")
    [void]$sb.AppendLine("					<token name=""shape"">2</token>")
    [void]$sb.AppendLine("					<bool name=""Anchored"">true</bool>")
    [void]$sb.AppendLine("					<bool name=""CanCollide"">$colStr</bool>")
    [void]$sb.AppendLine("					<float name=""Transparency"">$(F $trans)</float>")
    [void]$sb.AppendLine("					<token name=""Material"">$matCode</token>")
    [void]$sb.AppendLine("					$(ColorXml 'Color' $r $g $b)")
    Write-CFrame $sb $x $y $z $rx $ry $rz "					"
    [void]$sb.AppendLine("					<Vector3 name=""size""><X>$(F $height)</X><Y>$(F $diam)</Y><Z>$(F $diam)</Z></Vector3>")
    [void]$sb.AppendLine("				</Properties>")
    if ($children) { & $children $sb }
    [void]$sb.AppendLine("			</Item>")
}

function Add-Ball {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$name,
        [double]$x, [double]$y, [double]$z,
        [double]$diam,
        [string]$mat = "Slate",
        [int]$r = 128, [int]$g = 128, [int]$b = 128,
        [bool]$collide = $false
    )
    $script:partCounts[$script:currentModelKey]++
    $ref = Next-Ref "RBX_B"
    $matCode = if ($matMap.ContainsKey($mat)) { $matMap[$mat] } else { 800 }
    $colStr = $collide.ToString().ToLowerInvariant()

    [void]$sb.AppendLine("			<Item class=""Part"" referent=""$ref"">")
    [void]$sb.AppendLine("				<Properties>")
    [void]$sb.AppendLine("					<string name=""Name"">$name</string>")
    [void]$sb.AppendLine("					<token name=""shape"">0</token>")
    [void]$sb.AppendLine("					<bool name=""Anchored"">true</bool>")
    [void]$sb.AppendLine("					<bool name=""CanCollide"">$colStr</bool>")
    [void]$sb.AppendLine("					<float name=""Transparency"">0</float>")
    [void]$sb.AppendLine("					<token name=""Material"">$matCode</token>")
    [void]$sb.AppendLine("					$(ColorXml 'Color' $r $g $b)")
    Write-CFrame $sb $x $y $z 0 0 0 "					"
    [void]$sb.AppendLine("					<Vector3 name=""size""><X>$(F $diam)</X><Y>$(F $diam)</Y><Z>$(F $diam)</Z></Vector3>")
    [void]$sb.AppendLine("				</Properties>")
    [void]$sb.AppendLine("			</Item>")
}

function Add-Wedge {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$name,
        [double]$x, [double]$y, [double]$z,
        [double]$sx, [double]$sy, [double]$sz,
        [string]$mat = "Brick",
        [int]$r = 148, [int]$g = 66, [int]$b = 46,
        [bool]$collide = $true,
        [double]$rx = 0.0, [double]$ry = 0.0, [double]$rz = 0.0
    )
    $script:partCounts[$script:currentModelKey]++
    $ref = Next-Ref "RBX_W"
    $matCode = if ($matMap.ContainsKey($mat)) { $matMap[$mat] } else { 896 }
    $colStr = $collide.ToString().ToLowerInvariant()

    [void]$sb.AppendLine("			<Item class=""WedgePart"" referent=""$ref"">")
    [void]$sb.AppendLine("				<Properties>")
    [void]$sb.AppendLine("					<string name=""Name"">$name</string>")
    [void]$sb.AppendLine("					<bool name=""Anchored"">true</bool>")
    [void]$sb.AppendLine("					<bool name=""CanCollide"">$colStr</bool>")
    [void]$sb.AppendLine("					<float name=""Transparency"">0</float>")
    [void]$sb.AppendLine("					<token name=""Material"">$matCode</token>")
    [void]$sb.AppendLine("					$(ColorXml 'Color' $r $g $b)")
    Write-CFrame $sb $x $y $z $rx $ry $rz "					"
    [void]$sb.AppendLine("					<Vector3 name=""size""><X>$(F $sx)</X><Y>$(F $sy)</Y><Z>$(F $sz)</Z></Vector3>")
    [void]$sb.AppendLine("				</Properties>")
    [void]$sb.AppendLine("			</Item>")
}

function Write-PointLight {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$name = "PointLight",
        [int]$r = 255, [int]$g = 198, [int]$b = 135,
        [double]$brightness = 0.95,
        [double]$range = 38.0,
        [bool]$shadows = $true
    )
    $lRef = Next-Ref "RBX_LGT"
    $shStr = $shadows.ToString().ToLowerInvariant()
    [void]$sb.AppendLine("				<Item class=""PointLight"" referent=""$lRef"">")
    [void]$sb.AppendLine("					<Properties>")
    [void]$sb.AppendLine("						<string name=""Name"">$name</string>")
    [void]$sb.AppendLine("						$(ColorXml 'Color' $r $g $b)")
    [void]$sb.AppendLine("						<float name=""Brightness"">$(F $brightness)</float>")
    [void]$sb.AppendLine("						<float name=""Range"">$(F $range)</float>")
    [void]$sb.AppendLine("						<bool name=""Shadows"">$shStr</bool>")
    [void]$sb.AppendLine("					</Properties>")
    [void]$sb.AppendLine("				</Item>")
}

# Arco radial en plano X-Y (orientado Norte-Sur, espesor en Z)
function Add-ArchXY {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$prefix,
        [double]$cx, [double]$springY, [double]$cz,
        [double]$radiusInner, [double]$radialHeight, [double]$depthZ,
        [int]$segments = 9,
        [string]$mat = "Sandstone",
        [int]$r = 152, [int]$g = 144, [int]$b = 134,
        [int]$kr = 92, [int]$kg = 88, [int]$kb = 84
    )
    $rMid = $radiusInner + ($radialHeight * 0.5)
    $dTheta = [Math]::PI / $segments
    $midIdx = [int][Math]::Floor($segments / 2)

    for ($i = 0; $i -lt $segments; $i++) {
        $theta = ($i + 0.5) * $dTheta
        $isKey = ($i -eq $midIdx)
        $h = $radialHeight + $(if ($isKey) { 0.45 } else { 0.0 })
        $d = $depthZ + $(if ($isKey) { 0.35 } else { 0.0 })
        $chord = 2.0 * $rMid * [Math]::Sin($dTheta * 0.5) * 1.04
        $vx = $cx + [Math]::Cos($theta) * ($rMid + $(if ($isKey) { 0.15 } else { 0.0 }))
        $vy = $springY + [Math]::Sin($theta) * ($rMid + $(if ($isKey) { 0.15 } else { 0.0 }))
        $rotZDeg = ($theta * 180.0 / [Math]::PI) - 90.0

        if ($isKey) {
            Add-Box $sb "${prefix}_Clave" $vx $vy $cz $chord $h $d "Slate" $kr $kg $kb $true 0.0 0.0 0.0 0.0 $rotZDeg
        } else {
            Add-Box $sb "${prefix}_Dovela_$i" $vx $vy $cz $chord $h $d $mat $r $g $b $true 0.0 0.0 0.0 0.0 $rotZDeg
        }
    }
}

# Arco radial en plano Z-Y (orientado Este-Oeste, espesor en X)
function Add-ArchZY {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$prefix,
        [double]$cx, [double]$springY, [double]$cz,
        [double]$radiusInner, [double]$radialHeight, [double]$depthX,
        [int]$segments = 9,
        [string]$mat = "Sandstone",
        [int]$r = 152, [int]$g = 144, [int]$b = 134,
        [int]$kr = 92, [int]$kg = 88, [int]$kb = 84
    )
    $rMid = $radiusInner + ($radialHeight * 0.5)
    $dTheta = [Math]::PI / $segments
    $midIdx = [int][Math]::Floor($segments / 2)

    for ($i = 0; $i -lt $segments; $i++) {
        $theta = ($i + 0.5) * $dTheta
        $isKey = ($i -eq $midIdx)
        $h = $radialHeight + $(if ($isKey) { 0.45 } else { 0.0 })
        $d = $depthX + $(if ($isKey) { 0.35 } else { 0.0 })
        $chord = 2.0 * $rMid * [Math]::Sin($dTheta * 0.5) * 1.04
        $vz = $cz + [Math]::Cos($theta) * ($rMid + $(if ($isKey) { 0.15 } else { 0.0 }))
        $vy = $springY + [Math]::Sin($theta) * ($rMid + $(if ($isKey) { 0.15 } else { 0.0 }))
        $rotXDeg = 90.0 - ($theta * 180.0 / [Math]::PI)

        if ($isKey) {
            Add-Box $sb "${prefix}_Clave" $cx $vy $vz $d $h $chord "Slate" $kr $kg $kb $true 0.0 0.0 $rotXDeg 0.0 0.0
        } else {
            Add-Box $sb "${prefix}_Dovela_$i" $cx $vy $vz $d $h $chord $mat $r $g $b $true 0.0 0.0 $rotXDeg 0.0 0.0
        }
    }
}

# Cubierta piramidal de 4 aguas con WedgeParts (sin huecos)
function Add-PyramidRoof4 {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$prefix,
        [double]$cx, [double]$baseY, [double]$cz,
        [double]$width, [double]$height,
        [string]$mat = "Brick",
        [int]$r = 148, [int]$g = 66, [int]$b = 46
    )
    $half = $width * 0.5
    $cy = $baseY + ($height * 0.5)
    # Norte (borde bajo en -Z, cumbrera en cz)
    Add-Wedge $sb "${prefix}_Norte" $cx $cy ($cz - $half * 0.5) $width $height $half $mat $r $g $b $true 0 0 0
    # Sur (borde bajo en +Z, cumbrera en cz)
    Add-Wedge $sb "${prefix}_Sur" $cx $cy ($cz + $half * 0.5) $width $height $half $mat $r $g $b $true 0 180 0
    # Oeste (borde bajo en -X, cumbrera en cx)
    Add-Wedge $sb "${prefix}_Oeste" ($cx - $half * 0.5) $cy $cz $width $height $half $mat $r $g $b $true 0 90 0
    # Este (borde bajo en +X, cumbrera en cx)
    Add-Wedge $sb "${prefix}_Este" ($cx + $half * 0.5) $cy $cz $width $height $half $mat $r $g $b $true 0 -90 0
}


# ==============================================================================
# 1. GENERACIÓN DE INSTANCIAS DE LIGHTING (assets/lighting/*.rbxmx)
# ==============================================================================

function Build-LightingAssets {
    # Atmosphere.rbxmx
    $sb = New-XmlBuilder
    [void]$sb.AppendLine('	<Item class="Atmosphere" referent="RBX_Atmosphere_Andina">')
    [void]$sb.AppendLine('		<Properties>')
    [void]$sb.AppendLine('			<string name="Name">Atmosphere</string>')
    [void]$sb.AppendLine('			<float name="Density">0.28</float>')
    [void]$sb.AppendLine('			<float name="Offset">0.15</float>')
    [void]$sb.AppendLine("			$(ColorXml 'Color' 145 150 175)")
    [void]$sb.AppendLine("			$(ColorXml 'Decay' 72 65 82)")
    [void]$sb.AppendLine('			<float name="Glare">0.12</float>')
    [void]$sb.AppendLine('			<float name="Haze">1.1</float>')
    [void]$sb.AppendLine('		</Properties>')
    [void]$sb.AppendLine('	</Item>')
    Save-XmlBuilder $sb (Join-Path $lightDir "Atmosphere.rbxmx")

    # ColorCorrection.rbxmx
    $sb = New-XmlBuilder
    [void]$sb.AppendLine('	<Item class="ColorCorrectionEffect" referent="RBX_ColorCorrection_Andina">')
    [void]$sb.AppendLine('		<Properties>')
    [void]$sb.AppendLine('			<string name="Name">ColorCorrection</string>')
    [void]$sb.AppendLine('			<bool name="Enabled">true</bool>')
    [void]$sb.AppendLine('			<float name="Brightness">0.02</float>')
    [void]$sb.AppendLine('			<float name="Contrast">0.14</float>')
    [void]$sb.AppendLine('			<float name="Saturation">-0.08</float>')
    [void]$sb.AppendLine("			$(ColorXml 'TintColor' 242 236 248)")
    [void]$sb.AppendLine('		</Properties>')
    [void]$sb.AppendLine('	</Item>')
    Save-XmlBuilder $sb (Join-Path $lightDir "ColorCorrection.rbxmx")

    # Bloom.rbxmx
    $sb = New-XmlBuilder
    [void]$sb.AppendLine('	<Item class="BloomEffect" referent="RBX_Bloom_Andino">')
    [void]$sb.AppendLine('		<Properties>')
    [void]$sb.AppendLine('			<string name="Name">Bloom</string>')
    [void]$sb.AppendLine('			<bool name="Enabled">true</bool>')
    [void]$sb.AppendLine('			<float name="Intensity">0.35</float>')
    [void]$sb.AppendLine('			<float name="Size">18</float>')
    [void]$sb.AppendLine('			<float name="Threshold">1.6</float>')
    [void]$sb.AppendLine('		</Properties>')
    [void]$sb.AppendLine('	</Item>')
    Save-XmlBuilder $sb (Join-Path $lightDir "Bloom.rbxmx")

    # DepthOfField.rbxmx
    $sb = New-XmlBuilder
    [void]$sb.AppendLine('	<Item class="DepthOfFieldEffect" referent="RBX_DOF_Andino">')
    [void]$sb.AppendLine('		<Properties>')
    [void]$sb.AppendLine('			<string name="Name">DepthOfField</string>')
    [void]$sb.AppendLine('			<bool name="Enabled">true</bool>')
    [void]$sb.AppendLine('			<float name="FarIntensity">0.18</float>')
    [void]$sb.AppendLine('			<float name="FocusDistance">65</float>')
    [void]$sb.AppendLine('			<float name="InFocusRadius">85</float>')
    [void]$sb.AppendLine('			<float name="NearIntensity">0</float>')
    [void]$sb.AppendLine('		</Properties>')
    [void]$sb.AppendLine('	</Item>')
    Save-XmlBuilder $sb (Join-Path $lightDir "DepthOfField.rbxmx")

    # Sky.rbxmx
    $sb = New-XmlBuilder
    [void]$sb.AppendLine('	<Item class="Sky" referent="RBX_Sky_Andino">')
    [void]$sb.AppendLine('		<Properties>')
    [void]$sb.AppendLine('			<string name="Name">Sky</string>')
    [void]$sb.AppendLine('			<int name="StarCount">3000</int>')
    [void]$sb.AppendLine('			<bool name="CelestialBodiesShown">true</bool>')
    [void]$sb.AppendLine('			<float name="SunAngularSize">14</float>')
    [void]$sb.AppendLine('		</Properties>')
    [void]$sb.AppendLine('	</Item>')
    Save-XmlBuilder $sb (Join-Path $lightDir "Sky.rbxmx")
}


# ==============================================================================
# 2. GENERACIÓN DE PLAZA COLONIAL (assets/world/PlazaColonial.rbxmx)
# ==============================================================================

function Build-PlazaColonial {
    $sb = New-XmlBuilder
    $primaryRef = "RBX_Primary_PlazaColonial"
    Open-RootModel $sb "PlazaColonial" $primaryRef

    # --- A. Basamento Volcánico, Damero de Andesita y Crucero ---
    Open-SubFolder $sb "Basamento_Y_Pavimento"
    # Cara superior exacta en Y = 0.0
    Add-Box $sb "Basamento_Volcanico" 0 -3.0 0 240 6.0 240 "Cobblestone" 58 56 54 $true -customRef $primaryRef

    # Crucero peatonal Norte-Sur (Z = -50 a +82) y Este-Oeste (X = -82 a +82) en Y_top = 0.08
    Add-Box $sb "Crucero_Norte" 0 0.0 -29.5 18.0 0.16 41.0 "Slate" 82 80 78 $true
    Add-Box $sb "Crucero_Sur"   0 0.0  45.5 18.0 0.16 73.0 "Slate" 82 80 78 $true
    Add-Box $sb "Crucero_Oeste" -45.5 0.0 0 73.0 0.16 16.0 "Slate" 82 80 78 $true
    Add-Box $sb "Crucero_Este"   45.5 0.0 0 73.0 0.16 16.0 "Slate" 82 80 78 $true

    # Bordillos de piedra sillar enmarcando el crucero (Y_top = 0.09)
    foreach ($sx in @(-9.3, 9.3)) {
        Add-Box $sb "Bordillo_NS_N_$sx" $sx 0.005 -30.0 0.6 0.17 40.0 "Sandstone" 106 100 92 $false
        Add-Box $sb "Bordillo_NS_S_$sx" $sx 0.005  46.0 0.6 0.17 72.0 "Sandstone" 106 100 92 $false
    }
    foreach ($sz in @(-8.3, 8.3)) {
        Add-Box $sb "Bordillo_EO_O_$sz" -46.0 0.005 $sz 72.0 0.17 0.6 "Sandstone" 106 100 92 $false
        Add-Box $sb "Bordillo_EO_E_$sz"  46.0 0.005 $sz 72.0 0.17 0.6 "Sandstone" 106 100 92 $false
    }

    # Medallón octogonal central enmarcando la fuente (Y_top = 0.09..0.10)
    Add-Box $sb "Explanada_Central_A" 0 0.01 0 28.0 0.16 28.0 "Slate" 82 80 78 $true
    Add-Box $sb "Explanada_Central_B" 0 0.015 0 28.0 0.16 28.0 "Slate" 76 74 72 $true -ry 45
    Add-Box $sb "Estrella_Sillar_A"   0 0.02 0 23.0 0.16 23.0 "Sandstone" 104 98 90 $false -ry 22.5

    # Andenes perimetrales frente a los soportales (Y_top = 0.22)
    Add-Box $sb "Anden_Oeste" -78.0 0.01 10.0 8.0 0.42 152.0 "Slate" 86 84 80 $true
    Add-Box $sb "Anden_Este"   78.0 0.01 10.0 8.0 0.42 152.0 "Slate" 86 84 80 $true
    Add-Box $sb "Anden_Sur_O" -46.0 0.01 78.0 60.0 0.42 8.0 "Slate" 86 84 80 $true
    Add-Box $sb "Anden_Sur_E"  46.0 0.01 78.0 60.0 0.42 8.0 "Slate" 86 84 80 $true

    # Damero de cintas y losas de andesita en los 4 cuadrantes (Y_top = 0.04, CanCollide = false)
    foreach ($qx in @(-56, -42, -28, 28, 42, 56)) {
        Add-Box $sb "Faja_Damero_X_$qx" $qx -0.02 12.0 0.9 0.12 118.0 "Slate" 78 76 74 $false
    }
    foreach ($qz in @(-38, -24, 24, 38, 52, 66)) {
        Add-Box $sb "Faja_Damero_Z_$qz" 0 -0.02 $qz 146.0 0.12 0.9 "Slate" 78 76 74 $false
    }
    foreach ($lx in @(-49, -35, 35, 49)) {
        foreach ($lz in @(-31, 31, 45, 59)) {
            Add-Box $sb "Losa_Andesita_${lx}_${lz}" $lx -0.015 $lz 8.5 0.11 8.5 "Slate" 82 80 78 $false
        }
    }
    Close-SubFolder $sb

    # --- B. Fuente Colonial Monumental Octogonal en (0, 0, 0) ---
    Open-SubFolder $sb "Fuente_Colonial_Monumental"
    # Dos gradas octogonales escalonadas (0..0.45 y 0.45..0.90)
    foreach ($ang in @(0, 45)) {
        Add-Box $sb "Grada_Inf_$ang" 0 0.225 0 21.0 0.45 21.0 "Sandstone" 112 106 98 $true -ry $ang
        Add-Box $sb "Grada_Sup_$ang" 0 0.675 0 18.2 0.45 18.2 "Slate" 94 90 86 $true -ry $ang
    }
    # Suelo húmedo interior del estanque y espejo de agua semitransparente
    Add-Cyl $sb "Fondo_Estanque_Piedra" 0 1.02 0 15.6 0.24 "Slate" 42 46 48 $true "Y"
    Add-Cyl $sb "Espejo_Agua_Colonial"  0 2.42 0 15.4 0.28 "Glass" 52 92 104 $false "Y" -trans 0.34

    # 8 muretes rotados a 45° formando un octágono real + albardillas + pilastras esquineras
    $octR = 8.1
    for ($k = 0; $k -lt 8; $k++) {
        $deg = $k * 45.0
        $rad = $deg * [Math]::PI / 180.0
        $mx = [Math]::Sin($rad) * $octR
        $mz = [Math]::Cos($rad) * $octR
        Add-Box $sb "Murete_Octogonal_$k"     $mx 1.88 $mz 6.95 1.96 1.15 "Sandstone" 126 118 108 $true -ry $deg
        Add-Box $sb "Albardilla_Octogonal_$k" $mx 2.98 $mz 7.35 0.34 1.55 "Slate" 96 92 88 $true -ry $deg
        Add-Box $sb "Tablero_Tallado_$k"      ([Math]::Sin($rad) * ($octR + 0.58)) 1.88 ([Math]::Cos($rad) * ($octR + 0.58)) 4.6 1.1 0.18 "Slate" 86 82 78 $false -ry $deg

        # Pilastra esquinera en cada vértice (22.5° + k*45°)
        $vDeg = 22.5 + ($k * 45.0)
        $vRad = $vDeg * [Math]::PI / 180.0
        $vx = [Math]::Sin($vRad) * ($octR + 0.45)
        $vz = [Math]::Cos($vRad) * ($octR + 0.45)
        Add-Box $sb "Pilastra_Estanque_$k" $vx 2.02 $vz 1.35 2.30 1.35 "Slate" 84 80 76 $true -ry $vDeg
    }

    # Pedestal central estriado, mascarones de bronce, 2 tazas superpuestas y pináculo
    Add-Box $sb "Plinto_Central_Fuente" 0 1.85 0 4.6 1.9 4.6 "Slate" 78 75 72 $true
    Add-Cyl $sb "Fuste_Central_Fuente"  0 4.65 0 3.2 3.8 "Sandstone" 132 124 114 $true "Y"
    for ($fl = 0; $fl -lt 8; $fl++) {
        $fRad = ($fl * 45.0) * [Math]::PI / 180.0
        Add-Cyl $sb "Estria_Pedestal_$fl" ([Math]::Sin($fRad) * 1.58) 4.65 ([Math]::Cos($fRad) * 1.58) 0.42 3.5 "Sandstone" 146 138 126 $false "Y"
    }
    for ($sp = 0; $sp -lt 4; $sp++) {
        $sRad = ($sp * 90.0) * [Math]::PI / 180.0
        $sDeg = $sp * 90.0
        Add-Box $sb "Mascaron_Bronce_$sp" ([Math]::Sin($sRad) * 2.1) 3.6 ([Math]::Cos($sRad) * 2.1) 0.85 0.85 0.9 "Metal" 122 98 54 $false -ry $sDeg
        Add-Cyl $sb "Chorro_Agua_$sp"     ([Math]::Sin($sRad) * 3.1) 2.95 ([Math]::Cos($sRad) * 3.1) 0.22 1.35 "Glass" 165 205 215 $false "Y" -trans 0.55
    }
    # Primera taza superior (Y = 6.6)
    Add-Cyl $sb "Taza_Inferior_Base"  0 6.45 0 5.0 0.45 "Slate" 92 88 84 $true "Y"
    Add-Cyl $sb "Taza_Inferior_Plato" 0 6.90 0 7.8 0.55 "Sandstone" 134 126 116 $true "Y"
    Add-Cyl $sb "Agua_Taza_Inferior"  0 7.12 0 7.0 0.16 "Glass" 62 104 116 $false "Y" -trans 0.35
    # Balaustre superior y segunda taza (Y = 10.4)
    Add-Cyl $sb "Balaustre_Superior"  0 8.75 0 2.1 3.2 "Sandstone" 132 124 114 $true "Y"
    Add-Cyl $sb "Anillo_Bronce_Sup"   0 8.75 0 2.45 0.35 "Metal" 126 102 56 $false "Y"
    Add-Cyl $sb "Taza_Superior_Plato" 0 10.45 0 4.6 0.50 "Sandstone" 138 130 120 $true "Y"
    # Pináculo de bronce envejecido (hasta Y = 13.8)
    Add-Cyl  $sb "Pinaculo_Base_Bronce" 0 11.35 0 1.35 1.4 "Metal" 118 94 52 $false "Y"
    Add-Ball $sb "Pinaculo_Pina_Bronce" 0 12.35 0 1.45 "Metal" 128 104 58 $false
    Add-Cyl  $sb "Pinaculo_Aguja"       0 13.35 0 0.28 1.5 "Metal" 112 88 48 $false "Y"
    Add-Box  $sb "Pinaculo_Cruz_H"      0 13.75 0 1.05 0.18 0.18 "Metal" 128 104 58 $false
    Close-SubFolder $sb

    # --- C. 4 Parterres / Jardineras de Cantera Tallada (±34, 0, ±24) ---
    Open-SubFolder $sb "Parterres_Coloniales"
    $planters = @(
        @{ tag = "NO"; x = -34.0; z = -24.0 },
        @{ tag = "NE"; x =  34.0; z = -24.0 },
        @{ tag = "SO"; x = -34.0; z =  24.0 },
        @{ tag = "SE"; x =  34.0; z =  24.0 }
    )
    foreach ($pl in $planters) {
        $px = $pl.x; $pz = $pl.z; $tg = $pl.tag
        $pw = 16.0; $pd = 11.0
        # Bordillos biselados de piedra sillar (altura 1.25)
        Add-Box $sb "Bordillo_N_$tg" $px 0.55 ($pz - $pd * 0.5) ($pw + 0.8) 1.10 0.9 "Sandstone" 128 120 110 $true
        Add-Box $sb "Bordillo_S_$tg" $px 0.55 ($pz + $pd * 0.5) ($pw + 0.8) 1.10 0.9 "Sandstone" 128 120 110 $true
        Add-Box $sb "Bordillo_O_$tg" ($px - $pw * 0.5) 0.55 $pz 0.9 1.10 ($pd - 0.8) "Sandstone" 128 120 110 $true
        Add-Box $sb "Bordillo_E_$tg" ($px + $pw * 0.5) 0.55 $pz 0.9 1.10 ($pd - 0.8) "Sandstone" 128 120 110 $true
        # Remate moldurado superior (biselado)
        Add-Box $sb "Albardilla_N_$tg" $px 1.18 ($pz - $pd * 0.5) ($pw + 1.2) 0.22 1.25 "Slate" 96 92 88 $true
        Add-Box $sb "Albardilla_S_$tg" $px 1.18 ($pz + $pd * 0.5) ($pw + 1.2) 0.22 1.25 "Slate" 96 92 88 $true
        Add-Box $sb "Albardilla_O_$tg" ($px - $pw * 0.5) 1.18 $pz 1.25 0.22 ($pd + 0.4) "Slate" 96 92 88 $true
        Add-Box $sb "Albardilla_E_$tg" ($px + $pw * 0.5) 1.18 $pz 1.25 0.22 ($pd + 0.4) "Slate" 96 92 88 $true

        # Mojones esquineros tallados
        foreach ($cx in @(-1, 1)) {
            foreach ($cz in @(-1, 1)) {
                Add-Box  $sb "Mojon_${tg}_${cx}_${cz}" ($px + $cx * $pw * 0.5) 0.82 ($pz + $cz * $pd * 0.5) 1.45 1.64 1.45 "Slate" 88 84 80 $true
                Add-Ball $sb "Pomo_${tg}_${cx}_${cz}"  ($px + $cx * $pw * 0.5) 1.85 ($pz + $cz * $pd * 0.5) 0.95 "Sandstone" 132 124 114 $false
            }
        }

        # Tierra húmeda y setos bajos podados
        Add-Box $sb "Tierra_Humeda_$tg" $px 0.52 $pz ($pw - 0.8) 0.95 ($pd - 0.8) "Slate" 52 40 32 $true
        Add-Box $sb "Seto_N_$tg" $px 1.55 ($pz - $pd * 0.5 + 1.2) ($pw - 2.2) 1.15 1.3 "Grass" 48 74 44 $false
        Add-Box $sb "Seto_S_$tg" $px 1.55 ($pz + $pd * 0.5 - 1.2) ($pw - 2.2) 1.15 1.3 "Grass" 48 74 44 $false
        Add-Box $sb "Seto_O_$tg" ($px - $pw * 0.5 + 1.3) 1.55 $pz 1.3 1.15 ($pd - 3.2) "Grass" 48 74 44 $false
        Add-Box $sb "Seto_E_$tg" ($px + $pw * 0.5 - 1.3) 1.55 $pz 1.3 1.15 ($pd - 3.2) "Grass" 48 74 44 $false

        # Árbol colonial podado de copa escalonada (cedro/arrayán quiteño)
        Add-Cyl $sb "Tronco_Arbol_$tg" $px 4.6 $pz 1.45 7.4 "Wood" 68 46 32 $true "Y"
        Add-Box $sb "Rama_O_$tg" ($px - 1.4) 7.4 $pz 3.2 0.55 0.55 "Wood" 68 46 32 $false -rz 28
        Add-Box $sb "Rama_E_$tg" ($px + 1.4) 7.4 $pz 3.2 0.55 0.55 "Wood" 68 46 32 $false -rz -28
        Add-Box $sb "Copa_Nivel1_$tg" $px 8.6  $pz 9.6 2.2 8.2 "Grass" 46 72 43 $false -ry 8
        Add-Box $sb "Copa_Nivel2_$tg" $px 10.6 $pz 7.4 2.0 6.4 "Grass" 54 82 48 $false -ry 28
        Add-Box $sb "Copa_Nivel3_$tg" $px 12.3 $pz 4.6 1.6 4.2 "Grass" 62 90 54 $false -ry 12
    }
    Close-SubFolder $sb

    # --- D. 8 Bancas Coloniales de Hierro Forjado y Cedro Oscuro ---
    Open-SubFolder $sb "Bancas_Coloniales"
    # rotY define hacia dónde mira el asiento (-Z local rotado por rotY)
    $benches = @(
        @{ id = 1; x = -23.5; z = -24.0; ry = -90.0 }, # Mira al Este (+X, hacia crucero norte)
        @{ id = 2; x =  23.5; z = -24.0; ry =  90.0 }, # Mira al Oeste (-X, hacia crucero norte)
        @{ id = 3; x = -23.5; z =  24.0; ry = -90.0 }, # Mira al Este (+X, hacia arena central)
        @{ id = 4; x =  23.5; z =  24.0; ry =  90.0 }, # Mira al Oeste (-X, hacia arena central)
        @{ id = 5; x = -34.0; z = -16.2; ry = 180.0 }, # Mira al Sur (+Z, hacia pasillo E-O)
        @{ id = 6; x =  34.0; z = -16.2; ry = 180.0 }, # Mira al Sur (+Z, hacia pasillo E-O)
        @{ id = 7; x = -34.0; z =  31.8; ry = 180.0 }, # Mira al Sur (+Z, hacia plaza sur)
        @{ id = 8; x =  34.0; z =  31.8; ry = 180.0 }  # Mira al Sur (+Z, hacia plaza sur)
    )
    foreach ($bn in $benches) {
        $bx = $bn.x; $bz = $bn.z; $ry = $bn.ry; $bid = $bn.id
        $rad = $ry * [Math]::PI / 180.0
        $cos = [Math]::Cos($rad); $sin = [Math]::Sin($rad)

        # Función local de transformación (lx, lz) -> mundo (wx, wz)
        foreach ($sideL in @(-2.6, 2.6)) {
            # Patas y apoyabrazos de hierro forjado
            $wx = $bx + $cos * $sideL
            $wz = $bz - $sin * $sideL
            Add-Box $sb "Banca_${bid}_Pata_$sideL"  $wx 0.90 $wz 0.25 1.80 1.85 "Metal" 30 32 36 $true -ry $ry
            Add-Box $sb "Banca_${bid}_Brazo_$sideL" $wx 2.25 $wz 0.22 0.18 1.90 "Metal" 30 32 36 $false -ry $ry
        }
        # 3 listones de cedro para el asiento
        foreach ($lz in @(-0.55, 0.0, 0.55)) {
            $wx = $bx + $sin * $lz
            $wz = $bz + $cos * $lz
            Add-Box $sb "Banca_${bid}_Asiento_$lz" $wx 1.72 $wz 6.2 0.18 0.45 "Wood" 74 44 28 $true -ry $ry
        }
        # Respaldo de cedro oscuro (en +Z local = parte trasera de la banca)
        foreach ($byOff in @(2.25, 2.80)) {
            $lz = 0.82
            $wx = $bx + $sin * $lz
            $wz = $bz + $cos * $lz
            Add-Box $sb "Banca_${bid}_Respaldo_$byOff" $wx $byOff $wz 6.2 0.42 0.18 "Wood" 74 44 28 $true -ry $ry
        }
    }
    Close-SubFolder $sb

    # --- E. Escalinata de 8 Peldaños (0.4 studs c/u) y Atrio Norte (Y = 3.2) ---
    Open-SubFolder $sb "Escalinata_Y_Atrio_Norte"
    # Plataforma principal del Atrio (Y_top = 3.2, Z = -66 a -106, ancho 164 studs)
    Add-Box $sb "Plataforma_Atrio_Norte" 0 1.60 -86.0 164.0 3.20 40.0 "Slate" 86 83 80 $true
    # Cenefas de piedra sillar sobre el atrio (Y_top = 3.24)
    Add-Box $sb "Cenefa_Atrio_Central" 0 3.21 -68.0 76.0 0.06 3.2 "Sandstone" 114 108 98 $false
    Add-Box $sb "Alfombra_Piedra_Atrio" 0 3.21 -78.0 18.0 0.06 22.0 "Sandstone" 106 100 92 $false

    # 8 peldaños centrales (X = -38..+38, ancho 76) y 2 escalinatas auxiliares laterales (X = ±62, ancho 12)
    for ($st = 1; $st -le 8; $st++) {
        $topY = $st * 0.40
        $frontZ = -50.0 - (($st - 1) * 2.0)
        $backZ  = -66.0
        $depth  = $backZ - $frontZ # macizo escalonado sin huecos inferiores
        # Wait: $backZ es más negativo (-66), $frontZ es mayor (-50), así que largo = $frontZ - $backZ
        $lenZ   = $frontZ - $backZ
        $cenZ   = ($frontZ + $backZ) * 0.5
        $cenY   = $topY * 0.5
        Add-Box $sb "Peldano_Atrio_Central_$st" 0 $cenY $cenZ 76.0 $topY $lenZ "Slate" 92 89 85 $true
        Add-Box $sb "Peldano_Atrio_Oeste_$st" -62.0 $cenY $cenZ 12.0 $topY $lenZ "Slate" 90 87 83 $true
        Add-Box $sb "Peldano_Atrio_Este_$st"   62.0 $cenY $cenZ 12.0 $topY $lenZ "Slate" 90 87 83 $true
    }

    # Balaustradas laterales de la escalinata (gualderas y pedestales en X = ±39.5)
    foreach ($sx in @(-39.5, 39.5)) {
        Add-Box  $sb "Pedestal_Bajo_Esc_$sx"  $sx 2.10 -50.5 3.2 4.2 3.2 "Sandstone" 122 114 104 $true
        Add-Ball $sb "Remate_Bajo_Esc_$sx"    $sx 4.65 -50.5 1.55 "Slate" 92 88 84 $false
        Add-Box  $sb "Gualdera_Escalinata_$sx" $sx 3.10 -58.2 2.4 3.4 13.5 "Sandstone" 116 108 98 $true -rx -11.3
        Add-Box  $sb "Pedestal_Alto_Esc_$sx"  $sx 4.75 -65.5 3.2 3.1 3.2 "Sandstone" 122 114 104 $true
        Add-Ball $sb "Remate_Alto_Esc_$sx"    $sx 6.75 -65.5 1.55 "Slate" 92 88 84 $false
    }

    # Balaustradas de piedra en el borde frontal del atrio (Z = -65.5, dejando libres las escalinatas)
    $balSegments = @(
        @{ tag = "IntO"; x1 = -55.5; x2 = -41.0 },
        @{ tag = "IntE"; x1 =  41.0; x2 =  55.5 },
        @{ tag = "ExtO"; x1 = -81.5; x2 = -68.5 },
        @{ tag = "ExtE"; x1 =  68.5; x2 =  81.5 }
    )
    foreach ($seg in $balSegments) {
        $midX = ($seg.x1 + $seg.x2) * 0.5
        $segW = $seg.x2 - $seg.x1
        $stg  = $seg.tag
        Add-Box $sb "Zocalo_Pretil_$stg"    $midX 3.55 -65.5 $segW 0.70 1.5 "Slate" 86 82 78 $true
        Add-Box $sb "Pasamano_Pretil_$stg"  $midX 5.85 -65.5 ($segW + 0.4) 0.45 1.8 "Sandstone" 124 116 106 $true
        $numB = [int][Math]::Floor($segW / 2.4)
        for ($bi = 0; $bi -le $numB; $bi++) {
            $bx = $seg.x1 + 0.8 + $bi * (($segW - 1.6) / [Math]::Max(1, $numB))
            Add-Cyl $sb "Balaustre_${stg}_$bi" $bx 4.75 -65.5 0.65 1.85 "Sandstone" 130 122 112 $false "Y"
        }
    }
    Close-SubFolder $sb

    # --- F. SpawnLocation Oficial Integrado en (0, 0.5, 56) mirando al Norte -Z ---
    $spawnRef = Next-Ref "RBX_SPAWN"
    [void]$sb.AppendLine("		<Item class=""SpawnLocation"" referent=""$spawnRef"">")
    [void]$sb.AppendLine("			<Properties>")
    [void]$sb.AppendLine("				<string name=""Name"">SpawnLocation</string>")
    [void]$sb.AppendLine("				<bool name=""Anchored"">true</bool>")
    [void]$sb.AppendLine("				<bool name=""CanCollide"">true</bool>")
    [void]$sb.AppendLine("				<bool name=""Neutral"">true</bool>")
    [void]$sb.AppendLine("				<int name=""Duration"">0</int>")
    [void]$sb.AppendLine("				<float name=""Transparency"">1</float>")
    Write-CFrame $sb 0.0 0.5 56.0 0.0 0.0 0.0 "				"
    [void]$sb.AppendLine("				<Vector3 name=""size""><X>10</X><Y>1</Y><Z>10</Z></Vector3>")
    [void]$sb.AppendLine("			</Properties>")
    [void]$sb.AppendLine("		</Item>")
    $script:partCounts[$script:currentModelKey]++

    # --- G. 8 Faroles Coloniales de Hierro Forjado (Iluminación Controlada) ---
    Open-SubFolder $sb "Faroles_Coloniales_Forja"
    $lampCoords = @(
        @{ id = 1; x = -16.0; z = -16.0 },
        @{ id = 2; x =  16.0; z = -16.0 },
        @{ id = 3; x = -16.0; z =  16.0 },
        @{ id = 4; x =  16.0; z =  16.0 },
        @{ id = 5; x = -24.0; z = -48.0 },
        @{ id = 6; x =  24.0; z = -48.0 },
        @{ id = 7; x = -24.0; z =  52.0 },
        @{ id = 8; x =  24.0; z =  52.0 }
    )
    foreach ($lp in $lampCoords) {
        $lx = $lp.x; $lz = $lp.z; $lid = $lp.id
        # Pedestal escalonado de piedra volcánica y sillar
        Add-Box $sb "Farol_${lid}_BasePiedra"   $lx 0.45 $lz 2.4 0.90 2.4 "Slate" 74 72 70 $true
        Add-Box $sb "Farol_${lid}_DadoSillar"   $lx 1.55 $lz 1.7 1.30 1.7 "Sandstone" 118 110 100 $true
        Add-Box $sb "Farol_${lid}_CornisaBase"  $lx 2.32 $lz 2.0 0.25 2.0 "Slate" 82 80 76 $true
        # Fuste esbelto de hierro forjado y brazo cruzado
        Add-Cyl $sb "Farol_${lid}_CollarinInf"  $lx 2.95 $lz 0.95 1.0 "Metal" 28 30 34 $true "Y"
        Add-Cyl $sb "Farol_${lid}_FusteHierro"  $lx 7.35 $lz 0.46 7.8 "Metal" 28 30 34 $true "Y"
        Add-Cyl $sb "Farol_${lid}_NudoForja"    $lx 10.6 $lz 0.72 0.4 "Metal" 36 38 42 $false "Y"
        Add-Box $sb "Farol_${lid}_CrucetaForja" $lx 10.9 $lz 2.1 0.18 0.18 "Metal" 28 30 34 $false
        # Linterna acristalada ámbar suave + PointLight único controlado
        Add-Box $sb "Farol_${lid}_PlatoLinterna" $lx 11.35 $lz 1.15 0.16 1.15 "Metal" 28 30 34 $false
        Add-Box $sb "Farol_${lid}_CristalAmbar"  $lx 12.15 $lz 0.92 1.45 0.92 "Neon" 232 174 106 $false -trans 0.28 -children {
            param($xmlSb)
            Write-PointLight $xmlSb "LuzFarolColonial_$lid" 255 198 135 0.95 38.0 $true
        }
        # Montantes esquineros de la jaula, sombrerete y remate
        foreach ($cx in @(-0.48, 0.48)) {
            foreach ($cz in @(-0.48, 0.48)) {
                Add-Box $sb "Farol_${lid}_Arista_${cx}_${cz}" ($lx + $cx) 12.15 ($lz + $cz) 0.12 1.55 0.12 "Metal" 24 26 30 $false
            }
        }
        Add-Box  $sb "Farol_${lid}_Sombrerete" $lx 13.02 $lz 1.45 0.28 1.45 "Metal" 28 30 34 $false
        Add-Box  $sb "Farol_${lid}_Cupulin"    $lx 13.32 $lz 0.90 0.35 0.90 "Metal" 34 36 40 $false
        Add-Cyl  $sb "Farol_${lid}_Pinaculo"   $lx 13.78 $lz 0.16 0.65 "Metal" 122 98 54 $false "Y"
    }
    Close-SubFolder $sb

    Close-RootModel $sb
    Save-XmlBuilder $sb (Join-Path $worldDir "PlazaColonial.rbxmx")
}


# ==============================================================================
# 3. GENERACIÓN DE FACHADA MONUMENTAL DE IGLESIA (assets/world/FachadaIglesia.rbxmx)
# ==============================================================================

function Build-FachadaIglesia {
    $sb = New-XmlBuilder
    $primaryRef = "RBX_Primary_FachadaIglesia"
    Open-RootModel $sb "FachadaIglesia" $primaryRef

    # Base sobre Atrio Y = 3.2; ancho total 144 studs (X = -72..+72), Z = -70..-102
    # --- A. Cuerpo Principal, Zócalo Volcánico, Muros de Sillar y Cúpula Trasera ---
    Open-SubFolder $sb "Cuerpo_Nave_Y_Cupula"
    Add-Box $sb "Zocalo_Volcanico_Principal" 0 6.70 -86.0 144.0 7.0 32.0 "Slate" 64 62 60 $true -customRef $primaryRef
    Add-Box $sb "Cornisa_Zocalo_Iglesia"     0 10.45 -85.8 145.2 0.65 32.8 "Slate" 78 75 72 $true

    # Volumen de la Nave Central y Naves Laterales (X = -38..+38, altura 44 studs -> Y = 3.2..47.2)
    Add-Box $sb "Muro_Nave_Central" 0 28.8 -86.2 76.0 36.8 31.2 "Sandstone" 152 144 134 $true
    # Alas laterales exteriores de cierre (X = ±62..±72, completando los 144 studs exactos)
    foreach ($side in @(-1, 1)) {
        Add-Box $sb "Ala_Conventual_Muro_$side" ($side * 67.0) 21.8 -86.2 10.0 23.2 31.0 "Sandstone" 144 136 126 $true
        Add-Box $sb "Ala_Conventual_Cornisa_$side" ($side * 67.0) 33.8 -85.8 11.2 1.1 32.4 "Slate" 86 82 78 $true
        Add-Box $sb "Ala_Conventual_Pretil_$side"  ($side * 67.0) 35.6 -71.2 10.4 2.5 1.8 "Sandstone" 148 140 130 $true
        Add-Wedge $sb "Ala_Conventual_Tejado_$side" ($side * 67.0) 36.2 -86.5 10.2 3.8 29.0 "Brick" 142 64 44 $true 0 $(if ($side -lt 0) { 90 } else { -90 }) 0
    }

    # Hiladas de sillar y pilastras gigantes en las calles laterales de la fachada (X = ±27)
    foreach ($hy in @(16.5, 23.0, 29.5, 36.0, 42.5)) {
        Add-Box $sb "Imposta_Sillar_Fachada_$hy" 0 $hy -70.4 76.6 0.45 0.6 "Slate" 98 94 88 $false
    }
    foreach ($side in @(-1, 1)) {
        $sx = $side * 28.0
        # Portadas menores de las naves laterales (puerta de cedro + arco + óculo elíptico)
        Add-Box $sb "Porton_Lateral_Cedro_$side" $sx 9.4 -70.35 6.8 12.4 0.8 "Wood" 64 38 24 $true
        Add-Box $sb "Jamba_Lat_Izq_$side" ($sx - 3.9) 9.4 -70.0 1.2 12.4 1.4 "Slate" 82 78 74 $true
        Add-Box $sb "Jamba_Lat_Der_$side" ($sx + 3.9) 9.4 -70.0 1.2 12.4 1.4 "Slate" 82 78 74 $true
        Add-ArchXY $sb "Arco_Portada_Lat_$side" $sx 15.4 -70.0 3.4 1.3 1.5 7 "Sandstone" 142 134 124 84 80 76
        Add-Box $sb "Cornisa_Portada_Lat_$side" $sx 21.4 -69.7 10.6 0.85 2.1 "Slate" 86 82 78 $true
        # Óculo barroco abocinado sobre las puertas laterales
        Add-Cyl $sb "Oculo_Lateral_Marco_$side" $sx 32.5 -70.2 5.4 1.2 "Slate" 88 84 80 $false "Z"
        Add-Cyl $sb "Oculo_Lateral_Vidrio_$side" $sx 32.5 -70.3 3.8 0.9 "Glass" 44 48 58 $false "Z"
    }
    Add-Box $sb "Cornisa_Coronamiento_Nave" 0 46.8 -85.6 77.6 1.4 33.2 "Slate" 84 80 76 $true

    # Gran Cúpula Colonial Trasera sobre Tambor (Z = -90, silueta monumental)
    Add-Cyl  $sb "Tambor_Cupula_Mayor"   0 52.0 -90.0 26.0 9.5 "Sandstone" 148 140 130 $true "Y"
    Add-Cyl  $sb "Cornisa_Tambor_Mayor"  0 57.0 -90.0 27.6 0.9 "Slate" 86 82 78 $true "Y"
    Add-Ball $sb "MediaNaranja_Cupula"   0 57.2 -90.0 25.0 "Slate" 132 66 48 $true
    Add-Cyl  $sb "Linterna_Cupula_Mayor" 0 70.8 -90.0 6.2 4.8 "Sandstone" 154 146 136 $true "Y"
    Add-Ball $sb "Cupulin_Mayor"         0 73.4 -90.0 5.8 "Slate" 138 68 48 $false
    Add-Box  $sb "Cruz_Cupula_V"         0 77.5 -90.0 0.55 4.2 0.55 "Metal" 42 40 38 $false
    Add-Box  $sb "Cruz_Cupula_H"         0 78.2 -90.0 2.40 0.50 0.50 "Metal" 42 40 38 $false
    Close-SubFolder $sb

    # --- B. Portada Barroca Central de 3 Cuerpos (La Compañía / San Francisco) ---
    Open-SubFolder $sb "Portada_Barroca_Tres_Cuerpos"
    # Respaldo saliente de sillería fina (retablo pétreo exterior)
    Add-Box $sb "Retablo_Petreo_Cuerpo1" 0 15.6 -69.5 38.0 24.8 2.8 "Sandstone" 162 153 142 $true
    Add-Box $sb "Retablo_Petreo_Cuerpo2" 0 36.8 -69.6 34.0 17.6 2.6 "Sandstone" 162 153 142 $true

    # Gran Portón de Cedro Claveteado en Arco (14 studs ancho x 20 studs alto: Y = 3.2..23.2)
    Add-Box $sb "Umbral_Porton_Mayor" 0 3.55 -68.8 16.0 0.70 3.2 "Slate" 72 70 68 $true
    Add-Box $sb "Hoja_Cedro_Oeste" -3.55 10.2 -69.8 6.9 13.8 0.9 "Wood" 62 36 22 $true
    Add-Box $sb "Hoja_Cedro_Este"   3.55 10.2 -69.8 6.9 13.8 0.9 "Wood" 62 36 22 $true
    Add-Cyl $sb "Timpano_Cedro_Arco" 0 16.4 -69.8 13.8 0.9 "Wood" 58 34 20 $true "Z"
    Add-Box $sb "Parteluz_Tallado_Central" 0 11.5 -69.25 0.55 16.4 0.55 "Wood" 48 28 16 $false

    # Casetones y claveteado colonial de bronce en el gran portón
    foreach ($dx in @(-5.0, -2.1, 2.1, 5.0)) {
        foreach ($dy in @(5.8, 9.2, 12.6, 15.8)) {
            Add-Box $sb "Caseton_Porton_${dx}_${dy}" $dx $dy -69.32 2.1 2.4 0.22 "Wood" 76 46 28 $false
            Add-Cyl $sb "Clavo_Bronce_${dx}_${dy}"   $dx $dy -69.18 0.34 0.22 "Metal" 148 116 56 $false "Z"
        }
    }
    foreach ($kx in @(-1.4, 1.4)) {
        Add-Cyl $sb "Aldabon_Bronce_$kx" $kx 8.8 -69.10 0.75 0.25 "Metal" 156 124 62 $false "Z"
    }

    # Jambas abocinadas y Gran Arquivolta de Medio Punto (radio interior 7.0 -> ancho 14, corona en Y = 23.2)
    foreach ($side in @(-1, 1)) {
        Add-Box $sb "Jamba_Mayor_Int_$side" ($side * 7.55) 9.8 -68.9 1.3 13.2 2.4 "Slate" 78 74 70 $true
        Add-Box $sb "Imposta_Arco_Mayor_$side" ($side * 7.65) 16.2 -68.7 2.1 0.65 2.8 "Slate" 92 88 84 $true
    }
    Add-ArchXY $sb "Arquivolta_Mayor_Int" 0 16.2 -68.8 7.0 1.45 2.4 13 "Sandstone" 150 142 132 76 72 68
    Add-ArchXY $sb "Arquivolta_Mayor_Ext" 0 16.2 -68.5 8.45 1.15 2.7 15 "Slate" 96 92 86 68 64 60

    # PRIMER CUERPO: 4 Columnas Barrocas Anilladas + 2 Hornacinas Laterales
    foreach ($cx in @(-16.4, -10.4, 10.4, 16.4)) {
        Add-Box $sb "Pedestal_Col_C1_$cx"  $cx 5.95 -67.8 2.6 5.5 2.6 "Slate" 76 73 70 $true
        Add-Box $sb "Cornisa_Ped_C1_$cx"   $cx 8.90 -67.8 3.0 0.45 3.0 "Sandstone" 142 134 124 $true
        Add-Cyl $sb "Basa_Col_C1_$cx"      $cx 9.35 -67.8 2.35 0.45 "Sandstone" 156 148 138 $true "Y"
        Add-Cyl $sb "Fuste_Barroco_C1_$cx" $cx 17.1 -67.8 1.85 15.1 "Sandstone" 168 158 146 $true "Y"
        # Anillos barrocos helicoidales/toroidales tallados y dorados tenues
        foreach ($ry in @(11.4, 14.2, 17.0, 19.8, 22.6)) {
            Add-Cyl $sb "Anillo_C1_${cx}_${ry}" $cx $ry -67.8 2.18 0.42 "Metal" 152 124 72 $false "Y"
        }
        Add-Cyl $sb "Capitel_C1_$cx"       $cx 25.1 -67.8 2.35 1.10 "Sandstone" 156 148 138 $true "Y"
        Add-Box $sb "Abaco_C1_$cx"         $cx 25.85 -67.8 2.75 0.45 2.75 "Slate" 86 82 78 $true
    }
    # 2 Hornacinas laterales en el Primer Cuerpo (X = ±13.4)
    foreach ($nx in @(-13.4, 13.4)) {
        Add-Box $sb "Nicho_Fondo_C1_$nx"   $nx 16.6 -69.1 3.4 8.6 0.9 "Slate" 48 46 46 $false
        Add-Box $sb "Repisa_Nicho_C1_$nx"  $nx 12.0 -68.4 3.8 0.75 1.8 "Sandstone" 144 136 126 $false
        Add-Cyl $sb "Venera_Nicho_C1_$nx"  $nx 20.8 -68.7 3.4 1.1 "Sandstone" 152 144 134 $false "Z"
        # Escultura estilizada en piedra andina dentro de la hornacina
        Add-Cyl  $sb "Escultura_Toga_C1_$nx"   $nx 15.2 -68.5 1.35 5.2 "Sandstone" 174 166 154 $false "Y"
        Add-Ball $sb "Escultura_Cabeza_C1_$nx" $nx 18.3 -68.5 1.05 "Sandstone" 174 166 154 $false
    }

    # Primer Entablamento Moldurado con Dentículos (Y = 26.1..29.0)
    Add-Box $sb "Arquitrabe_Cuerpo1" 0 26.55 -67.9 39.6 0.90 3.6 "Sandstone" 148 140 130 $true
    Add-Box $sb "Friso_Barroco_C1"   0 27.45 -68.0 39.2 0.95 3.4 "Slate" 88 84 80 $true
    for ($dx = -18; $dx -le 18; $dx += 2) {
        Add-Box $sb "Denticulo_C1_$dx" $dx 28.10 -66.8 0.85 0.45 1.4 "Sandstone" 158 150 140 $false
    }
    Add-Box $sb "Cornisa_Vuelo_C1"   0 28.65 -67.3 41.2 0.85 4.8 "Slate" 78 74 70 $true

    # SEGUNDO CUERPO: 4 Columnas Barrocas Anilladas (8 en total) + Aletas + Gran Rosetón Coral/Dorado
    foreach ($cx in @(-14.8, -9.4, 9.4, 14.8)) {
        Add-Box $sb "Pedestal_Col_C2_$cx"  $cx 30.6 -68.1 2.3 3.1 2.3 "Slate" 78 75 72 $true
        Add-Cyl $sb "Fuste_Barroco_C2_$cx" $cx 37.4 -68.1 1.58 10.5 "Sandstone" 168 158 146 $true "Y"
        foreach ($ry in @(33.8, 36.6, 39.4, 41.8)) {
            Add-Cyl $sb "Anillo_C2_${cx}_${ry}" $cx $ry -68.1 1.88 0.36 "Metal" 152 124 72 $false "Y"
        }
        Add-Cyl $sb "Capitel_C2_$cx"       $cx 43.1 -68.1 2.05 0.95 "Sandstone" 156 148 138 $true "Y"
        Add-Box $sb "Abaco_C2_$cx"         $cx 43.8 -68.1 2.40 0.40 2.40 "Slate" 86 82 78 $true
    }
    # Hornacinas menores y Aletas Barrocas Laterales en el Segundo Cuerpo
    foreach ($side in @(-1, 1)) {
        $nx = $side * 12.1
        Add-Box $sb "Nicho_Fondo_C2_$side" $nx 37.2 -69.2 2.8 6.8 0.8 "Slate" 48 46 46 $false
        Add-Cyl $sb "Estatua_C2_$side"     $nx 36.4 -68.8 1.1 4.2 "Sandstone" 172 164 152 $false "Y"
        # Aleta barroca inclinada y pináculo lateral
        Add-Wedge $sb "Aleta_Barroca_$side" ($side * 19.2) 34.5 -69.2 2.4 10.8 4.4 "Sandstone" 148 140 130 $true 0 $(if ($side -lt 0) { -90 } else { 90 }) 0
        Add-Box   $sb "Pinaculo_C2_Base_$side" ($side * 19.8) 30.8 -67.8 2.0 3.2 2.0 "Slate" 84 80 76 $false
        Add-Ball  $sb "Pinaculo_C2_Bola_$side" ($side * 19.8) 33.0 -67.8 1.35 "Sandstone" 154 146 136 $false
    }

    # GRAN ROSETÓN CORAL / DORADO RETROILUMINADO SUTILMENTE en (0, 37.2, -69.2)
    Add-ArchXY $sb "Moldura_Sup_Roseton" 0 37.2 -68.6 5.6 1.1 1.8 11 "Slate" 88 84 80 72 68 64
    Add-Cyl $sb "Roseton_Marco_Ext"  0 37.2 -69.0 11.2 1.4 "Slate" 84 80 76 $false "Z"
    Add-Cyl $sb "Roseton_Marco_Int"  0 37.2 -69.1 9.4  1.5 "Sandstone" 154 146 136 $false "Z"
    Add-Cyl $sb "Roseton_Vitral_Coral" 0 37.2 -69.35 8.8 0.8 "Neon" 226 136 78 $false "Z" -trans 0.22 -children {
        param($xmlSb)
        Write-PointLight $xmlSb "LuzRosetonBarroco" 255 178 108 0.68 22.0 $false
    }
    Add-Cyl $sb "Roseton_Centro_Oro" 0 37.2 -68.85 3.0 1.2 "Neon" 246 196 98 $false "Z" -trans 0.18
    Add-Cyl $sb "Roseton_Anillo_Bronce" 0 37.2 -68.75 3.6 1.3 "Metal" 142 112 56 $false "Z"
    # 8 radios pétreos de tracería barroca
    for ($sp = 0; $sp -lt 4; $sp++) {
        $deg = $sp * 45.0
        Add-Box $sb "Traceria_Roseton_$sp" 0 37.2 -68.80 9.2 0.38 1.25 "Slate" 72 68 64 $false -rz $deg
    }

    # Segundo Entablamento Moldurado (Y = 44.1..46.8)
    Add-Box $sb "Arquitrabe_Cuerpo2" 0 44.55 -68.2 35.6 0.90 3.2 "Sandstone" 148 140 130 $true
    Add-Box $sb "Friso_Cuerpo2"      0 45.45 -68.3 35.0 0.90 3.0 "Slate" 88 84 80 $true
    Add-Box $sb "Cornisa_Vuelo_C2"   0 46.35 -67.6 37.2 0.90 4.4 "Slate" 78 74 70 $true

    # TERCER CUERPO / REMATE: Frontón Curvo/Quebrado Superior + Templete + Cruz Monumental
    foreach ($side in @(-1, 1)) {
        Add-Box $sb "Fronton_Quebrado_Rama_$side" ($side * 10.6) 49.4 -68.2 11.4 1.6 3.6 "Slate" 82 78 74 $true -rz ($side * -22.0)
        Add-Box $sb "Fronton_Respaldo_$side"      ($side * 10.8) 48.2 -69.2 10.6 3.2 2.4 "Sandstone" 152 144 134 $true
        Add-Box $sb "Pinaculo_Remate_Base_$side"  ($side * 17.2) 48.6 -68.0 2.2 3.6 2.2 "Slate" 82 78 74 $false
        Add-Cyl $sb "Pinaculo_Remate_Aguja_$side" ($side * 17.2) 51.6 -68.0 1.2 2.6 "Sandstone" 158 150 140 $false "Y"
    }
    # Espadaña / Templete Central del Frontón con Sol Barroco Quiteño
    Add-Box  $sb "Templete_Central_C3"   0 51.8 -68.8 11.6 10.2 3.0 "Sandstone" 158 150 140 $true
    Add-ArchXY $sb "Arco_Fronton_Curvo"  0 55.6 -68.4 5.2 1.35 3.4 9 "Slate" 80 76 72 68 64 60
    Add-Cyl  $sb "Sol_Barroco_Emblema"   0 52.4 -67.2 4.2 0.55 "Metal" 196 156 68 $false "Z"
    Add-Box  $sb "Pedestal_Cruz_Mayor"   0 58.6 -68.6 3.6 2.4 3.2 "Slate" 76 72 68 $true
    Add-Box  $sb "Cruz_Monumental_V"     0 62.4 -68.6 1.15 6.2 1.15 "Slate" 88 84 80 $true
    Add-Box  $sb "Cruz_Monumental_H"     0 63.4 -68.6 4.20 1.05 1.05 "Slate" 88 84 80 $true
    Close-SubFolder $sb

    # --- C. 2 Torres Campanario Gemelas en X = -50 y X = +50 (24x24 studs, hasta Y = 72.5) ---
    Open-SubFolder $sb "Torres_Campanario_Gemelas"
    foreach ($side in @(-1, 1)) {
        $tx = $side * 50.0
        $tz = -82.0
        $tag = if ($side -lt 0) { "Oeste" } else { "Este" }

        # 1. Cuerpo Bajo Macizo (Y = 10.2..28.0, 24x24 studs) con sillares esquineros y troneras
        Add-Box $sb "Torre_${tag}_CuerpoBajo" $tx 19.1 $tz 24.0 17.8 24.0 "Sandstone" 148 140 130 $true
        foreach ($qx in @(-11.4, 11.4)) {
            foreach ($qz in @(-11.4, 11.4)) {
                Add-Box $sb "Torre_${tag}_Esquinero_${qx}_${qz}" ($tx + $qx) 19.1 ($tz + $qz) 2.2 17.8 2.2 "Slate" 84 80 76 $true
            }
        }
        # Troneras verticales (cara Sur hacia plaza y cara exterior)
        foreach ($ty in @(15.5, 22.5)) {
            Add-Box $sb "Torre_${tag}_Tronera_Marco_$ty" $tx $ty -69.9 2.6 4.4 0.8 "Slate" 82 78 74 $false
            Add-Box $sb "Torre_${tag}_Tronera_Vano_$ty"  $tx $ty -69.7 1.1 3.4 0.6 "Slate" 26 26 28 $false
        }
        Add-Box $sb "Torre_${tag}_Cornisa1" $tx 28.5 $tz 25.8 1.2 25.8 "Slate" 80 76 72 $true

        # 2. Cuerpo Medio Moldurado (Y = 29.1..44.0, 22x22 studs)
        Add-Box $sb "Torre_${tag}_CuerpoMedio" $tx 36.5 $tz 22.0 14.8 22.0 "Sandstone" 154 146 136 $true
        foreach ($qx in @(-10.4, 10.4)) {
            foreach ($qz in @(-10.4, 10.4)) {
                Add-Box $sb "Torre_${tag}_PilastraMedia_${qx}_${qz}" ($tx + $qx) 36.5 ($tz + $qz) 2.0 14.8 2.0 "Slate" 88 84 80 $true
            }
        }
        # Reloj / Óculo moldurado frontal
        Add-Cyl $sb "Torre_${tag}_MarcoReloj"  $tx 36.8 -70.8 7.2 0.9 "Slate" 82 78 74 $false "Z"
        Add-Cyl $sb "Torre_${tag}_EsferaReloj" $tx 36.8 -70.6 5.4 0.8 "Marble" 214 206 192 $false "Z"
        Add-Box $sb "Torre_${tag}_AgujaV"      $tx 37.6 -70.1 0.32 2.0 0.2 "Metal" 28 30 34 $false
        Add-Box $sb "Torre_${tag}_AgujaH"      ($tx + 0.7) 36.8 -70.1 1.6 0.30 0.2 "Metal" 28 30 34 $false
        Add-Box $sb "Torre_${tag}_Cornisa2"    $tx 44.4 $tz 24.4 1.2 24.4 "Slate" 78 74 70 $true

        # 4 Pináculos esquineros sobre la segunda cornisa
        foreach ($px in @(-10.8, 10.8)) {
            foreach ($pz in @(-10.8, 10.8)) {
                Add-Box  $sb "Torre_${tag}_PinBase_${px}_${pz}" ($tx + $px) 46.2 ($tz + $pz) 2.0 2.4 2.0 "Slate" 84 80 76 $false
                Add-Ball $sb "Torre_${tag}_PinBola_${px}_${pz}" ($tx + $px) 47.9 ($tz + $pz) 1.3 "Sandstone" 158 150 140 $false
            }
        }

        # 3. CAMPANARIO ABIERTO EN LOS 4 LADOS (Y = 45.0..59.2, sección 20x20 studs)
        Add-Box $sb "Torre_${tag}_PisoCampanario" $tx 45.3 $tz 20.4 0.8 20.4 "Slate" 74 70 68 $true
        # 4 Pilares esquineros macizos (4.2 x 12.6 x 4.2 -> dejan vano central abierto de 11.6 studs en los 4 lados!)
        foreach ($px in @(-7.9, 7.9)) {
            foreach ($pz in @(-7.9, 7.9)) {
                Add-Box $sb "Torre_${tag}_PilarCamp_${px}_${pz}" ($tx + $px) 51.8 ($tz + $pz) 4.2 12.4 4.2 "Sandstone" 156 148 138 $true
                Add-Box $sb "Torre_${tag}_ImpostaCamp_${px}_${pz}" ($tx + $px) 53.2 ($tz + $pz) 4.7 0.55 4.7 "Slate" 84 80 76 $true
            }
        }
        # Pretiles abalaustrados y Arcos Superiores en las 4 caras (Sur, Norte, Oeste, Este)
        foreach ($czOff in @(-8.8, 8.8)) {
            Add-Box $sb "Torre_${tag}_PretilNS_$czOff" $tx 46.6 ($tz + $czOff) 11.6 2.1 1.2 "Slate" 88 84 80 $true
            Add-ArchXY $sb "Torre_${tag}_ArcoNS_$czOff" $tx 52.2 ($tz + $czOff) 4.6 1.25 3.6 7 "Sandstone" 152 144 134 80 76 72
        }
        foreach ($cxOff in @(-8.8, 8.8)) {
            Add-Box $sb "Torre_${tag}_PretilEO_$cxOff" ($tx + $cxOff) 46.6 $tz 1.2 2.1 11.6 "Slate" 88 84 80 $true
            Add-ArchZY $sb "Torre_${tag}_ArcoEO_$cxOff" ($tx + $cxOff) 52.2 $tz 4.6 1.25 3.6 7 "Sandstone" 152 144 134 80 76 72
        }
        # Entablamento superior cerrando los 4 arcos del campanario (Y = 57.6..59.5)
        Add-Box $sb "Torre_${tag}_ArquitrabeCamp" $tx 58.1 $tz 20.6 1.2 20.6 "Sandstone" 152 144 134 $true
        Add-Box $sb "Torre_${tag}_CornisaCamp"    $tx 59.1 $tz 22.2 0.9 22.2 "Slate" 78 74 70 $true

        # CAMPANA DE BRONCE SUSPENDIDA VISIBLE EN EL CENTRO DEL CAMPANARIO
        Add-Box  $sb "Torre_${tag}_YugoMadera"    $tx 55.4 $tz 8.6 1.1 1.4 "Wood" 64 38 24 $false
        Add-Cyl  $sb "Torre_${tag}_CampanaCopa"   $tx 53.0 $tz 3.8 3.6 "Metal" 152 118 54 $false "Y"
        Add-Cyl  $sb "Torre_${tag}_CampanaBoca"   $tx 51.0 $tz 5.0 0.85 "Metal" 162 126 58 $false "Y" -children {
            param($xmlSb)
            Write-PointLight $xmlSb "LuzCampanario_$tag" 255 190 120 0.55 16.0 $false
        }
        Add-Ball $sb "Torre_${tag}_BadajoBronce"  $tx 50.3 $tz 1.15 "Metal" 96 76 38 $false

        # 4. Cúpula / Chapitel Escalonado (WedgeParts en 4 pendientes), Linterna y Cruz de Hierro (hasta Y = 72.5)
        Add-PyramidRoof4 $sb "Torre_${tag}_ChapitelBajo" $tx 59.55 $tz 20.4 4.2 "Brick" 142 64 44
        Add-Box          $sb "Torre_${tag}_TamborAlto"   $tx 63.95 $tz 11.6 1.2 11.6 "Slate" 84 80 76 $true
        Add-PyramidRoof4 $sb "Torre_${tag}_ChapitelAlto" $tx 64.55 $tz 11.2 2.8 "Brick" 148 68 48
        # Linterna y Cruz de Hierro Forjado (cumbre en Y = 72.5)
        Add-Box  $sb "Torre_${tag}_Linterna"   $tx 68.2 $tz 4.6 2.6 4.6 "Sandstone" 158 150 140 $true
        Add-Box  $sb "Torre_${tag}_CornisaLin" $tx 69.65 $tz 5.2 0.45 5.2 "Slate" 80 76 72 $true
        Add-Ball $sb "Torre_${tag}_OrbeBronce" $tx 70.35 $tz 1.5 "Metal" 148 116 56 $false
        Add-Box  $sb "Torre_${tag}_CruzHierroV" $tx 71.50 $tz 0.36 2.1 0.36 "Metal" 28 30 34 $false
        Add-Box  $sb "Torre_${tag}_CruzHierroH" $tx 71.85 $tz 1.55 0.32 0.32 "Metal" 28 30 34 $false
    }
    Close-SubFolder $sb

    Close-RootModel $sb
    Save-XmlBuilder $sb (Join-Path $worldDir "FachadaIglesia.rbxmx")
}


# ==============================================================================
# 4. GENERACIÓN DE FACHADAS LATERALES, CIERRE SUR Y PICHINCHA (FachadasLaterales.rbxmx)
# ==============================================================================

function Add-BalconQuitenoEO {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$tag,
        [double]$wallX,     # X de la fachada superior (ej. -82.5 o +82.5)
        [double]$dirToPlaza,# +1 para Portal Oeste (sale hacia +X), -1 para Portal Este (sale hacia -X)
        [double]$floorY,
        [double]$cz
    )
    $proj = 3.2
    $midX = $wallX + $dirToPlaza * ($proj * 0.5)
    $frontX = $wallX + $dirToPlaza * ($proj - 0.15)

    # 3 Ménsulas de cedro tallado
    foreach ($mz in @(-3.4, 0.0, 3.4)) {
        Add-Box $sb "${tag}_Mensula_$mz" $midX ($floorY - 0.55) ($cz + $mz) ($proj * 0.92) 0.65 0.50 "Wood" 68 40 26 $false
        Add-Box $sb "${tag}_Canecillo_$mz" ($wallX + $dirToPlaza * ($proj * 0.32)) ($floorY - 1.05) ($cz + $mz) ($proj * 0.6) 0.45 0.44 "Wood" 68 40 26 $false
    }
    # Losa del balcón
    Add-Box $sb "${tag}_Losa" $midX $floorY $cz $proj 0.42 8.6 "Sandstone" 132 124 114 $true
    # Barandales de hierro forjado negro
    $railTop = $floorY + 3.3
    $railBot = $floorY + 0.45
    $railMid = ($railTop + $railBot) * 0.5
    $railH   = $railTop - $railBot
    Add-Box $sb "${tag}_PasamanoFrente" $frontX $railTop $cz 0.20 0.18 8.6 "Metal" 26 28 32 $true
    Add-Box $sb "${tag}_TravesanoInf"   $frontX $railBot $cz 0.16 0.14 8.6 "Metal" 26 28 32 $false
    foreach ($sz in @(-4.2, 4.2)) {
        Add-Box $sb "${tag}_PasamanoLat_$sz" $midX $railTop ($cz + $sz) $proj 0.18 0.20 "Metal" 26 28 32 $true
        Add-Box $sb "${tag}_PosteEsq_$sz"    $frontX $railMid ($cz + $sz) 0.24 ($railH + 0.3) 0.24 "Metal" 26 28 32 $false
    }
    for ($bi = -3; $bi -le 3; $bi++) {
        Add-Cyl $sb "${tag}_Barrote_$bi" $frontX $railMid ($cz + $bi * 1.15) 0.12 $railH "Metal" 28 30 34 $false "Y"
    }

    # Puerta-ventana en relieve con vidrio oscuro reflectante
    Add-Box $sb "${tag}_MarcoVentana" ($wallX + $dirToPlaza * 0.25) ($floorY + 4.8) $cz 0.55 9.2 5.4 "Sandstone" 138 130 120 $false
    Add-Box $sb "${tag}_CornisaVent"  ($wallX + $dirToPlaza * 0.55) ($floorY + 9.65) $cz 1.15 0.55 6.2 "Slate" 88 84 80 $false
    Add-Box $sb "${tag}_VidrioOscuro" ($wallX + $dirToPlaza * 0.32) ($floorY + 4.7) $cz 0.50 8.2 4.1 "Glass" 26 32 42 $false 0.0 0.20
    Add-Box $sb "${tag}_ParteluzMad"  ($wallX + $dirToPlaza * 0.38) ($floorY + 4.7) $cz 0.52 8.2 0.24 "Wood" 64 38 24 $false
}

function Add-BalconQuitenoNS {
    param(
        [System.Text.StringBuilder]$sb,
        [string]$tag,
        [double]$cx,
        [double]$floorY,
        [double]$wallZ,
        [double]$dirToPlaza, # -1 para Fachada Sur (sale hacia -Z, Norte)
        [double]$width = 8.6
    )
    $proj = 3.2
    $midZ = $wallZ + $dirToPlaza * ($proj * 0.5)
    $frontZ = $wallZ + $dirToPlaza * ($proj - 0.15)

    $halfW = $width * 0.5
    foreach ($mx in @((-$halfW + 0.9), 0.0, ($halfW - 0.9))) {
        Add-Box $sb "${tag}_Mensula_$mx" ($cx + $mx) ($floorY - 0.55) $midZ 0.50 0.65 ($proj * 0.92) "Wood" 68 40 26 $false
    }
    Add-Box $sb "${tag}_Losa" $cx $floorY $midZ $width 0.42 $proj "Sandstone" 132 124 114 $true
    $railTop = $floorY + 3.3
    $railBot = $floorY + 0.45
    $railMid = ($railTop + $railBot) * 0.5
    $railH   = $railTop - $railBot
    Add-Box $sb "${tag}_PasamanoFrente" $cx $railTop $frontZ $width 0.18 0.20 "Metal" 26 28 32 $true
    Add-Box $sb "${tag}_TravesanoInf"   $cx $railBot $frontZ $width 0.14 0.16 "Metal" 26 28 32 $false
    foreach ($sx in @((-$halfW + 0.12), ($halfW - 0.12))) {
        Add-Box $sb "${tag}_PasamanoLat_$sx" ($cx + $sx) $railTop $midZ 0.20 0.18 $proj "Metal" 26 28 32 $true
    }
    $nBars = [int][Math]::Floor(($width - 1.2) / 1.25)
    for ($bi = 0; $bi -le $nBars; $bi++) {
        $bx = $cx - ($width - 1.2) * 0.5 + $bi * (($width - 1.2) / [Math]::Max(1, $nBars))
        Add-Cyl $sb "${tag}_Barrote_$bi" $bx $railMid $frontZ 0.12 $railH "Metal" 28 30 34 $false "Y"
    }
    if ($width -le 12.0) {
        Add-Box $sb "${tag}_MarcoVentana" $cx ($floorY + 4.8) ($wallZ + $dirToPlaza * 0.25) 5.4 9.2 0.55 "Sandstone" 138 130 120 $false
        Add-Box $sb "${tag}_CornisaVent"  $cx ($floorY + 9.65) ($wallZ + $dirToPlaza * 0.55) 6.2 0.55 1.15 "Slate" 88 84 80 $false
        Add-Box $sb "${tag}_VidrioOscuro" $cx ($floorY + 4.7) ($wallZ + $dirToPlaza * 0.32) 4.1 8.2 0.50 "Glass" 26 32 42 $false 0.0 0.20
    }
}

function Build-FachadasLaterales {
    $sb = New-XmlBuilder
    $primaryRef = "RBX_Primary_FachadasLaterales"
    Open-RootModel $sb "FachadasLaterales" $primaryRef

    # Ancla estructural en la base del Cierre Sur
    Add-Box $sb "Cimiento_Portales_Sur" 0 -1.0 95.0 216.0 2.0 26.0 "Slate" 62 60 58 $true -customRef $primaryRef

    # Tonos encalados coloniales cálidos desaturados (hueso, sillar crema, ocre pálido, caliza tibia)
    $houseColors = @(
        @{ r = 212; g = 203; b = 188 },
        @{ r = 202; g = 190; b = 172 },
        @{ r = 196; g = 176; b = 148 },
        @{ r = 208; g = 198; b = 184 }
    )

    # --- A. Portal Oeste (X = -82 a -108) y Portal Este (X = +82 a +108), Z = -66 a +86 ---
    foreach ($side in @(-1, 1)) {
        $sideTag = if ($side -lt 0) { "Oeste" } else { "Este" }
        $dirIn   = -$side # +1 para Oeste (hacia plaza +X), -1 para Este (hacia plaza -X)
        Open-SubFolder $sb "Portal_Colonial_$sideTag"

        # Suelo elevado del corredor del soportal (X = ±82..±92, Z = -66..+86, Y_top = 0.35)
        Add-Box $sb "Piso_Soportal_$sideTag"  ($side * 87.0) 0.175 10.0 10.2 0.35 152.0 "Slate" 82 79 75 $true
        # Techo artesonado de cedro del soportal (Y = 13.7)
        Add-Box $sb "Techo_Soportal_$sideTag" ($side * 87.0) 13.75 10.0 10.2 0.55 152.0 "Wood" 64 38 24 $true

        # Volumen interior planta baja (X = ±92..±108, Y = 0..14.0)
        Add-Box $sb "Muro_Fondo_PB_$sideTag"  ($side * 100.0) 7.0 10.0 16.0 14.0 152.0 "Sandstone" 186 176 162 $true
        Add-Box $sb "Zocalo_PB_$sideTag"      ($side * 91.9)  1.4 10.0 0.6  2.8  152.0 "Slate" 74 72 70 $false

        # Arquería real de piedra cada 16 studs (Z = -64, -48, -32, -16, 0, 16, 32, 48, 64, 80 -> 10 columnas, 9 vanos)
        $colX = $side * 83.2
        for ($ci = 0; $ci -lt 10; $ci++) {
            $cz = -64.0 + ($ci * 16.0)
            Add-Box $sb "Col_${sideTag}_Plinto_$ci"  $colX 1.15 $cz 2.7 2.3 2.7 "Slate" 76 74 70 $true
            Add-Cyl $sb "Col_${sideTag}_Fuste_$ci"   $colX 6.00 $cz 1.95 7.4 "Sandstone" 148 140 130 $true "Y"
            Add-Box $sb "Col_${sideTag}_Capitel_$ci" $colX 10.05 $cz 2.65 0.75 2.65 "Slate" 86 82 78 $true
            # Viga tirante de madera uniendo columna con muro interior
            Add-Box $sb "Viga_Soportal_${sideTag}_$ci" ($side * 87.6) 13.35 $cz 8.6 0.45 0.65 "Wood" 58 34 20 $false
        }

        # 9 Arcos de piedra, enjutas, portones de madera y ventanas con reja bajo los soportales
        for ($bi = 0; $bi -lt 9; $bi++) {
            $midZ = -56.0 + ($bi * 16.0)
            # Arco colonial de dovelas radiales en Z-Y (radio interior 6.6)
            Add-ArchZY $sb "Arco_Sop_${sideTag}_$bi" $colX 8.2 $midZ 6.6 1.25 2.3 7 "Sandstone" 146 138 128 82 78 74
            # Friso corrido sobre los arcos y cornisa de entrepiso
            Add-Box $sb "Dintel_Sop_${sideTag}_$bi" $colX 13.4 $midZ 2.4 1.6 16.0 "Sandstone" 152 144 134 $true

            # En el muro interior (X = ±92): alternar Portón Colonial de Cedro y Ventana con Reja
            $innerWallX = $side * 91.85
            if ($bi % 2 -eq 0) {
                Add-Box $sb "Porton_Casa_${sideTag}_$bi"  $innerWallX 4.9 $midZ 0.6 9.8 6.2 "Wood" 62 36 22 $false
                Add-Box $sb "Marco_Porton_${sideTag}_$bi" $innerWallX 5.2 $midZ 0.85 10.4 7.4 "Slate" 86 82 78 $false
            } else {
                Add-Box $sb "Ventana_PB_${sideTag}_$bi"   $innerWallX 6.4 $midZ 0.5 5.6 4.4 "Glass" 28 34 42 $false
                Add-Box $sb "Marco_VentPB_${sideTag}_$bi" $innerWallX 6.4 $midZ 0.8 6.4 5.2 "Sandstone" 134 126 116 $false
                # Reja de hierro forjado
                for ($ri = -1; $ri -le 1; $ri++) {
                    Add-Cyl $sb "Reja_V_${sideTag}_${bi}_$ri" ($innerWallX + $dirIn * 0.45) 6.4 ($midZ + $ri * 1.2) 0.14 6.0 "Metal" 26 28 32 $false "Y"
                }
            }
        }
        Add-Box $sb "Cornisa_Entrepiso_$sideTag" ($side * 83.0) 14.35 10.0 3.2 0.75 152.6 "Slate" 84 80 76 $true

        # 2 Apliques murales tenues por soportal (4 en total entre Oeste y Este)
        foreach ($az in @(-24.0, 40.0)) {
            $sconceX = $side * 91.2
            Add-Box $sb "Aplique_Soporte_${sideTag}_$az" $sconceX 9.8 $az 0.9 0.22 0.22 "Metal" 28 30 34 $false
            Add-Box $sb "Aplique_Farol_${sideTag}_$az"   ($sconceX + $dirIn * 0.45) 9.6 $az 0.55 0.95 0.55 "Neon" 232 172 104 $false -trans 0.32 -children {
                param($xmlSb)
                Write-PointLight $xmlSb "LuzSoportal_${sideTag}_$az" 255 192 128 0.62 22.0 $false
            }
        }

        # Planta Alta: 4 Casas Coloniales Quiteñas diferenciadas (Z = -66..+86 -> 4 tramos de 38 studs)
        for ($hi = 0; $hi -lt 4; $hi++) {
            $hz1 = -66.0 + ($hi * 38.0)
            $hzMid = $hz1 + 19.0
            $wallTop = if ($hi % 2 -eq 0) { 28.4 } else { 29.4 }
            $wallH   = $wallTop - 14.4
            $wallMidY = 14.4 + ($wallH * 0.5)
            $col = $houseColors[$hi]

            Add-Box $sb "Casona_${sideTag}_${hi}_MuroPA" ($side * 95.0) $wallMidY $hzMid 26.0 $wallH 38.0 "SmoothPlastic" $col.r $col.g $col.b $true
            # Pilastra divisoria de piedra volcánica
            Add-Box $sb "Casona_${sideTag}_${hi}_Pilastra" ($side * 82.0) $wallMidY ($hz1 + 0.5) 0.9 $wallH 1.4 "Slate" 86 82 78 $false
            # Cornisa bajo alero
            Add-Box $sb "Casona_${sideTag}_${hi}_CornisaSup" ($side * 82.0) ($wallTop - 0.35) $hzMid 1.2 0.7 38.0 "Sandstone" 142 134 124 $false

            # Tejado inclinado a 2 aguas de teja terracota (Brick RGB 148, 66, 46) + alero de vigas de madera
            $roofH = 6.2
            $roofY = $wallTop + ($roofH * 0.5)
            # Faldón delantero (cae hacia la plaza: largo 15 studs incluyendo 2 studs de alero hasta X = ±80)
            $frontSlopeX = $side * 87.5
            $backSlopeX  = $side * 101.5
            $rotFront = if ($side -lt 0) { -90.0 } else { 90.0 }
            $rotBack  = if ($side -lt 0) {  90.0 } else { -90.0 }
            Add-Wedge $sb "Casona_${sideTag}_${hi}_TejadoFrente" $frontSlopeX $roofY $hzMid 38.2 $roofH 15.0 "Brick" 148 66 46 $true 0 $rotFront 0
            Add-Wedge $sb "Casona_${sideTag}_${hi}_TejadoFondo"  $backSlopeX  $roofY $hzMid 38.2 $roofH 13.0 "Brick" 138 60 42 $true 0 $rotBack  0
            Add-Cyl   $sb "Casona_${sideTag}_${hi}_Cumbrera"     ($side * 95.0) ($wallTop + $roofH) $hzMid 0.9 38.2 "Brick" 122 52 36 $false "Z"

            # Alero de vigas / canecillos de madera cada 4.5 studs
            for ($rz = ($hz1 + 2.5); $rz -lt ($hz1 + 37.0); $rz += 4.5) {
                Add-Box $sb "Canecillo_${sideTag}_${hi}_$rz" ($side * 81.2) ($wallTop - 0.15) $rz 2.8 0.35 0.35 "Wood" 62 36 22 $false
            }
        }

        # 9 Balcones Quiteños salientes en Planta Alta alineados con los 9 vanos de la arquería
        for ($bi = 0; $bi -lt 9; $bi++) {
            $bz = -56.0 + ($bi * 16.0)
            Add-BalconQuitenoEO $sb "Balcon_${sideTag}_$bi" ($side * 82.0) $dirIn 15.2 $bz
        }
        Close-SubFolder $sb
    }

    # --- B. Cierre Sur: 2 Casonas Esquinadas + Arco Monumental de la Reina + Callejón Cerrado ---
    Open-SubFolder $sb "Cierre_Sur_Y_Arco_De_La_Reina"
    foreach ($side in @(-1, 1)) {
        $sTag = if ($side -lt 0) { "SurOeste" } else { "SurEste" }
        # Cada edificio va de X = ±16 a ±108 (ancho 92 studs), Z = +82 a +108 (fondo 26 studs)
        $wingMidX = $side * 62.0
        # Piso y techo del soportal sur (X = ±16..±82, Z = +82..+92)
        Add-Box $sb "Piso_Soportal_$sTag"  ($side * 49.0) 0.175 87.0 66.0 0.35 10.2 "Slate" 82 79 75 $true
        Add-Box $sb "Techo_Soportal_$sTag" ($side * 49.0) 13.75 87.0 66.0 0.55 10.2 "Wood" 64 38 24 $true
        # Volumen macizo trasero PB (X = ±16..±108, Z = +92..+108)
        Add-Box $sb "Muro_Fondo_PB_$sTag"  $wingMidX 7.0 100.0 92.0 14.0 16.0 "Sandstone" 188 178 164 $true

        # Columnas del soportal sur cada 16 studs (X = ±16, ±32, ±48, ±64, ±80 -> 4 arcos por ala)
        for ($ci = 0; $ci -lt 5; $ci++) {
            $cx = $side * (16.0 + $ci * 16.0)
            Add-Box $sb "Col_${sTag}_Plinto_$ci"  $cx 1.15 83.2 2.7 2.3 2.7 "Slate" 76 74 70 $true
            Add-Cyl $sb "Col_${sTag}_Fuste_$ci"   $cx 6.00 83.2 1.95 7.4 "Sandstone" 148 140 130 $true "Y"
            Add-Box $sb "Col_${sTag}_Capitel_$ci" $cx 10.05 83.2 2.65 0.75 2.65 "Slate" 86 82 78 $true
        }
        for ($bi = 0; $bi -lt 4; $bi++) {
            $midX = $side * (24.0 + $bi * 16.0)
            Add-ArchXY $sb "Arco_Sop_${sTag}_$bi" $midX 8.2 83.2 6.6 1.25 2.3 7 "Sandstone" 146 138 128 82 78 74
            Add-Box    $sb "Dintel_Sop_${sTag}_$bi" $midX 13.4 83.2 16.0 1.6 2.4 "Sandstone" 152 144 134 $true
            if ($bi % 2 -eq 0) {
                Add-Box $sb "Porton_PB_${sTag}_$bi" $midX 4.9 91.85 6.2 9.8 0.6 "Wood" 62 36 22 $false
            } else {
                Add-Box $sb "Ventana_PB_${sTag}_$bi" $midX 6.4 91.85 4.4 5.6 0.5 "Glass" 28 34 42 $false
            }
        }
        Add-Box $sb "Cornisa_Entrepiso_$sTag" ($side * 49.0) 14.35 83.0 66.4 0.75 3.2 "Slate" 84 80 76 $true

        # Planta Alta del edificio sur (X = ±16..±108, Z = +82..+108, Y = 14.4..28.8)
        Add-Box $sb "Muro_PA_$sTag" $wingMidX 21.6 95.0 92.0 14.4 26.0 "SmoothPlastic" 206 196 180 $true
        # Balcones quiteños mirando al Norte (-Z, hacia la plaza)
        for ($bi = 0; $bi -lt 4; $bi++) {
            $bx = $side * (24.0 + $bi * 16.0)
            Add-BalconQuitenoNS $sb "Balcon_${sTag}_$bi" $bx 15.2 82.0 -1.0 8.6
        }
        # Tejado inclinado a 2 aguas (Norte-Sur) de teja terracota + canecillos
        Add-Wedge $sb "Tejado_Frente_$sTag" $wingMidX 31.8 87.5  92.2 6.0 15.0 "Brick" 148 66 46 $true 0 0 0
        Add-Wedge $sb "Tejado_Fondo_$sTag"  $wingMidX 31.8 101.5 92.2 6.0 13.0 "Brick" 138 60 42 $true 0 180 0
        for ($rx = 18.0; $rx -le 80.0; $rx += 5.0) {
            Add-Box $sb "Canecillo_${sTag}_$rx" ($side * $rx) 28.65 81.2 0.35 0.35 2.8 "Wood" 62 36 22 $false
        }
    }

    # ARCO MONUMENTAL DE PIEDRA ("Arco de la Reina", X = -16..+16, Z = +82..+98)
    foreach ($side in @(-1, 1)) {
        Add-Box $sb "Estribo_ArcoReina_$side" ($side * 12.25) 8.5 90.0 7.5 17.0 16.4 "Slate" 78 75 72 $true
        Add-Box $sb "Imposta_ArcoReina_$side" ($side * 12.0)  9.2 89.8 8.2 0.75 17.0 "Sandstone" 142 134 124 $true
    }
    # Bóveda de cañón y arcos monumentales delantero y trasero (vano libre 17 studs: X = -8.5..+8.5)
    Add-ArchXY $sb "ArcoReina_Frente" 0 9.2 82.8 8.5 1.65 2.4 13 "Sandstone" 154 146 136 74 70 66
    Add-ArchXY $sb "ArcoReina_Boveda" 0 9.2 90.0 8.7 1.45 12.6 11 "Slate" 86 82 78 72 68 64
    Add-ArchXY $sb "ArcoReina_Fondo"  0 9.2 97.2 8.5 1.65 2.4 13 "Sandstone" 148 140 130 74 70 66
    Add-Box    $sb "Enjuta_ArcoReina" 0 18.2 90.0 32.0 2.6 16.2 "Sandstone" 152 144 134 $true
    # Farol colgante de forja bajo la bóveda del Arco de la Reina
    Add-Cyl $sb "Cadena_Farol_Arco" 0 16.6 88.0 0.16 2.4 "Metal" 26 28 32 $false "Y"
    Add-Box $sb "Farol_Boveda_Arco" 0 14.9 88.0 0.95 1.35 0.95 "Neon" 232 174 106 $false -trans 0.30 -children {
        param($xmlSb)
        Write-PointLight $xmlSb "LuzBovedaArcoReina" 255 194 130 0.72 26.0 $false
    }

    # Galería superior sobre el Arco de la Reina + Balcón Corrido + Tejado
    Add-Box $sb "Galeria_Sup_ArcoReina" 0 24.4 90.0 32.0 9.8 16.0 "SmoothPlastic" 212 204 190 $true
    Add-BalconQuitenoNS $sb "Balcon_Corrido_Reina" 0 19.6 82.0 -1.0 24.0
    foreach ($wx in @(-7.5, 0.0, 7.5)) {
        Add-Box $sb "Ventana_Galeria_$wx" $wx 23.8 81.8 3.6 6.8 0.55 "Glass" 26 32 42 $false 0.0 0.20
        Add-ArchXY $sb "ArcoVent_Galeria_$wx" $wx 27.0 81.75 1.8 0.65 0.8 5 "Sandstone" 146 138 128 84 80 76
    }
    Add-PyramidRoof4 $sb "Tejado_ArcoReina" 0 29.3 90.0 33.6 6.4 "Brick" 150 68 46
    Add-Box $sb "Cruz_ArcoReina_V" 0 36.8 90.0 0.28 2.2 0.28 "Metal" 28 30 34 $false
    Add-Box $sb "Cruz_ArcoReina_H" 0 37.2 90.0 1.25 0.24 0.24 "Metal" 28 30 34 $false

    # CALLEJÓN CORTO EN SOMBRA CERRADA AL FONDO (Z = +98..+118, cierra 100% la visual Sur)
    Add-Box $sb "Piso_Callejon_Sur"     0 -0.2 106.0 36.0 0.6 24.0 "Cobblestone" 52 50 48 $true
    Add-Box $sb "Muro_Callejon_Oeste"  -14.5 16.0 108.0 4.0 32.0 22.0 "Sandstone" 156 148 136 $true
    Add-Box $sb "Muro_Callejon_Este"    14.5 16.0 108.0 4.0 32.0 22.0 "Sandstone" 150 142 130 $true
    Add-Box $sb "Casona_Cierre_Callejon" 0 17.5 116.5 40.0 35.0 6.0 "Sandstone" 166 156 142 $true
    Add-Box $sb "Porton_Fondo_Callejon"  0 5.4  113.3 7.6 10.8 0.8 "Wood" 54 32 18 $true
    Add-ArchXY $sb "Arco_Fondo_Callejon" 0 10.6 113.2 3.8 1.2 1.2 7 "Slate" 78 74 70 64 60 58
    Add-Wedge $sb "Tejado_Fondo_Callejon" 0 37.5 115.0 40.0 5.0 8.0 "Brick" 134 58 40 $true 0 0 0
    Close-SubFolder $sb

    # --- C. Muros Conventuales de Enlace Norte (sellan esquinas X = ±72..±96, Z = -66..-102) ---
    Open-SubFolder $sb "Clausuras_Laterales_Norte"
    foreach ($side in @(-1, 1)) {
        $cTag = if ($side -lt 0) { "NO" } else { "NE" }
        Add-Box   $sb "Muro_Clausura_$cTag"   ($side * 84.0) 14.5 -84.0 24.0 29.0 36.0 "Sandstone" 158 150 138 $true
        Add-Box   $sb "Zocalo_Clausura_$cTag" ($side * 77.0) 5.2  -67.8 12.0 4.2  1.2  "Slate" 72 70 68 $true
        Add-Box   $sb "Puerta_Clausura_$cTag" ($side * 77.0) 7.6  -65.8 5.2  8.8  0.8  "Wood" 58 34 20 $true
        Add-ArchXY $sb "Arco_Clausura_$cTag"  ($side * 77.0) 11.8 -65.7 2.6  0.95 1.2 7 "Slate" 82 78 74 70 66 62
        Add-Wedge $sb "Tejadillo_Clausura_$cTag" ($side * 84.0) 31.2 -84.0 24.2 4.4 36.0 "Brick" 142 64 44 $true 0 0 0
    }
    Close-SubFolder $sb

    # --- D. Silueta Volcánica del Pichincha al Fondo Norte (Z = -175 a -220) ---
    Open-SubFolder $sb "Silueta_Volcan_Pichincha"
    # Faldones y cumbres escalonadas de roca basáltica detrás de las torres de la iglesia
    Add-Box   $sb "Macizo_Base_Pichincha"   0 42.0 -198.0 420.0 88.0 38.0 "Basalt" 40 42 50 $false
    Add-Wedge $sb "Ladera_Central_Oeste"  -58.0 108.0 -192.0 34.0 46.0 96.0 "Basalt" 38 40 48 $false 0 -90 0
    Add-Wedge $sb "Ladera_Central_Este"    42.0 104.0 -194.0 34.0 42.0 92.0 "Basalt" 38 40 48 $false 0  90 0
    Add-Box   $sb "Cumbre_Rucu_Pichincha" -18.0 96.0 -195.0 74.0 96.0 32.0 "Slate" 36 38 46 $false -rz -8
    Add-Wedge $sb "Cresta_Rucu_Izq"       -48.0 128.0 -194.0 28.0 34.0 54.0 "Slate" 34 36 44 $false -ry -90
    Add-Wedge $sb "Cresta_Rucu_Der"         6.0 128.0 -194.0 28.0 34.0 48.0 "Slate" 34 36 44 $false -ry  90
    Add-Box   $sb "Cumbre_Guagua_Oeste"  -125.0 84.0 -190.0 98.0 76.0 34.0 "Basalt" 42 44 52 $false -rz 11
    Add-Box   $sb "Estribo_Oriental_Este" 122.0 78.0 -190.0 98.0 68.0 34.0 "Basalt" 42 44 52 $false -rz -10
    Close-SubFolder $sb

    Close-RootModel $sb
    Save-XmlBuilder $sb (Join-Path $worldDir "FachadasLaterales.rbxmx")
}


# ==============================================================================
# EJECUCIÓN PRINCIPAL Y RESUMEN DE CONTEO
# ==============================================================================

Write-Host "=== Compilando Escenario Piloto Estático (Fase 2) ==="
Build-LightingAssets
Build-PlazaColonial
Build-FachadaIglesia
Build-FachadasLaterales

Write-Host "`n=== Resumen de Piezas Estáticas por Modelo ==="
$totalParts = 0
foreach ($k in $script:partCounts.Keys) {
    $c = $script:partCounts[$k]
    $totalParts += $c
    Write-Host ("  - {0,-22}: {1,5} partes" -f $k, $c)
}
Write-Host ("  TOTAL ESCENARIO PILOTO: {0,5} partes" -f $totalParts)
