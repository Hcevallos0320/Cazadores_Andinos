import * as THREE from 'three';

// ============================================================================
// CONFIGURACIÓN EDITABLE (100% QUITO — SIN CHIMBORAZO NI SUPAY CHAMÁN)
// ============================================================================
const RELEASE_LABEL = 'PRÓXIMAMENTE EN ROBLOX';
const TOTAL_DURATION = 59.0;

const SCENES = [
  {
    id: 'pacto',
    tab: 'El Pacto',
    start: 0.0,
    end: 6.0,
    kicker: 'QUITO · LA NOCHE DEL PACTO',
    title: 'LA PIEDRA QUE FALTÓ',
    subtitle: '«En el corazón de Quito... una sola piedra selló el abismo.»',
    pills: ['Leyenda de Quito', 'Misión de Cantuña'],
    lore: 'Cuenta la leyenda quiteña que el pacto por terminar el templo dejó una piedra sagrada oculta en las sombras. Recuperarla abre el sello superior de La Basílica.',
    stats: ['Ubicación: Catacumbas de Quito', 'Recompensa: Llave de la Basílica', 'Sistema: Misiones Progresivas de Cantuña'],
    bg: 0x07060b,
    fogColor: 0x0b0912,
    fogDensity: 0.042,
  },
  {
    id: 'plaza',
    tab: 'Plaza & Basílica',
    start: 6.0,
    end: 14.0,
    kicker: 'QUITO COLONIAL',
    title: 'LA BASÍLICA',
    subtitle: '«Acepta contratos, domina el Parry y entra a la noche.»',
    pills: ['3 Pisos Explorables', 'Misiones de Cantuña', 'Zona Inicial Nvl 1–3'],
    lore: 'La Plaza Colonial nocturna de Quito es tu punto de partida: habla con Cantuña, toma contratos repetibles en el Tablero de Misiones y prepárate ante la fachada neogótica de La Basílica.',
    stats: ['Enemigos Plaza: 6 Aya Humas (Nvl 1–3)', 'Contratos: Monedas para Tiendas y Forja', 'Zona Segura: Cantuña, Tablero y 3 Mercaderes'],
    bg: 0x0b1020,
    fogColor: 0x10162a,
    fogDensity: 0.018,
  },
  {
    id: 'nave',
    tab: 'Basílica 3 Pisos',
    start: 14.0,
    end: 21.0,
    kicker: 'INTERIOR DEL TEMPLO',
    title: 'TRES NIVELES DE SOMBRAS',
    subtitle: '«Cada pasillo y bóveda guarda ánimas más letales.»',
    pills: ['Enemigos Aleatorios Nvl 10–20', 'Combate con Telegrafiado'],
    lore: 'La nave monumental, las galerías del segundo piso y el puente de madera del tercer piso están infestados de ánimas. Cada golpe enemigo telegrafía su aviso antes de impactar.',
    stats: ['Pisos: Nave Principal · Galerías P2 · Puente P3', 'Rango de Nivel: 10 – 20 aleatorio', 'Botín: Monedas, XP y Plata de Forja'],
    bg: 0x090812,
    fogColor: 0x120f1e,
    fogDensity: 0.022,
  },
  {
    id: 'espiritus',
    tab: 'Aya Huma & Aurora',
    start: 21.0,
    end: 29.0,
    kicker: 'BESTIARIO DE QUITO',
    title: 'AYA HUMA & BELLA AURORA',
    subtitle: '«Lee cada destello: haz Parry al oro, esquiva el carmesí.»',
    pills: ['Botín: Plata para Forja', 'Invocación de Esqueletos'],
    lore: 'Los Aya Huma custodian la Plaza y los pasillos con tajos telegrafiados en oro y carmesí. Dentro de La Basílica, Bella Aurora invoca dos esqueletos de las sombras durante el combate.',
    stats: ['Destello Amarillo = Parry [F] (aturde 1.2 s)', 'Destello Rojo = Imbloqueable (Dash [Shift])', 'Bella Aurora: Invoca 2 Esqueletos cada 14 s'],
    bg: 0x0b0815,
    fogColor: 0x140d22,
    fogDensity: 0.028,
  },
  {
    id: 'tunda',
    tab: 'La Tunda',
    start: 29.0,
    end: 36.0,
    kicker: 'TORRE DE LA LINTERNA',
    title: 'LA TUNDA · NVL 22',
    subtitle: '«Solo quien rompa el sello de Cantuña podrá enfrentarla.»',
    pills: ['Minijefe', 'Recompensa: Constelaciones del Abismo'],
    lore: 'Sellada tras la reja de la Torre Superior. Una vez uses la Llave de la Basílica de Cantuña, la cámara circular dorada queda abierta para siempre en tu cuenta.',
    stats: ['Nivel Fijo: 22 (Minijefe)', 'Llave Permanente guardada en DataStore', 'Recompensa: Constelaciones del Abismo + Plata'],
    bg: 0x120a09,
    fogColor: 0x1a0e0c,
    fogDensity: 0.028,
  },
  {
    id: 'catacumbas',
    tab: 'Catacumbas',
    start: 36.0,
    end: 43.0,
    kicker: 'ENTRAÑAS DE QUITO',
    title: 'LAS CATACUMBAS · NVL 25',
    subtitle: '«Donde el agua oscura susurra y despierta el guardián final.»',
    pills: ['Jefe de Catacumbas', 'Constelaciones del Abismo'],
    lore: 'Laberintos de osarios, runas rojas y un riachuelo subterráneo conducen al Salón del Trono Azul Gélido, donde aguarda el colosal Jefe de las Catacumbas (Nivel 25).',
    stats: ['Nivel Jefe: 25 · 6 Brazos y Espada Colosal', 'Arena: Salón Azul del Trono', 'Recompensa: 2–3 Constelaciones del Abismo'],
    bg: 0x050c18,
    fogColor: 0x081528,
    fogDensity: 0.025,
  },
  {
    id: 'forja',
    tab: 'Forja & Abismo',
    start: 43.0,
    end: 51.0,
    kicker: 'FORJA & PROFUNDIDADES',
    title: 'FORJA TU LEYENDA',
    subtitle: '«Evoluciona tu acero de 1.0 a 5.0... y desciende al secreto bajo Quito.»',
    pills: ['Forja 1.0 → 5.0', 'Plata y Constelaciones', 'Próximamente'],
    lore: 'Forja y asciende tus armas y armaduras de 1.0 hasta 5.0 con Plata y Constelaciones. Más allá del Anciano Guardián duerme la Ciudad Subterránea oculta bajo Quito.',
    stats: ['Subniveles (X.0 → X.5): Plata + Monedas', 'Ascensiones (X.5 → X+1.0): Constelaciones', 'Expansión: Ciudad Subterránea bajo Quito'],
    bg: 0x070d14,
    fogColor: 0x0c1622,
    fogDensity: 0.017,
  },
  {
    id: 'cierre',
    tab: 'Cierre',
    start: 51.0,
    end: 59.0,
    kicker: 'QUITO · FANTASÍA OSCURA ANDINA',
    title: 'CAZADORES ANDINOS',
    subtitle: '« Wañunqanki... o cazarás en las sombras »',
    pills: ['Próximamente en Roblox'],
    lore: 'Cazadores Andinos: La Basílica — RPG de acción dark fantasy ambientado en las leyendas nocturnas de Quito, Ecuador.',
    stats: ['Combate Souls-like con Parry y Dash', '10 Armas y 5 Armaduras Forjables (1.0 → 5.0)', 'Lanzamiento: Próximamente en Roblox'],
    bg: 0x040307,
    fogColor: 0x06040a,
    fogDensity: 0.032,
  },
];

// ============================================================================
// UTILIDADES DE INTERPOLACIÓN Y GEOMETRÍA LOW-POLY
// ============================================================================
const clamp01 = (v) => Math.max(0, Math.min(1, v));
const smoothstep = (t) => {
  const c = clamp01(t);
  return c * c * (3 - 2 * c);
};
const lerp = (a, b, t) => a + (b - a) * t;
const v3 = (x, y, z) => new THREE.Vector3(x, y, z);

function matStd(color, roughness = 0.82, metalness = 0.12, emissive = 0x000000, emissiveIntensity = 0) {
  return new THREE.MeshStandardMaterial({
    color,
    roughness,
    metalness,
    emissive,
    emissiveIntensity,
    flatShading: true,
  });
}

function addBox(parent, w, h, d, x, y, z, mat, rx = 0, ry = 0, rz = 0) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat);
  m.position.set(x, y, z);
  m.rotation.set(rx, ry, rz);
  parent.add(m);
  return m;
}

function addCyl(parent, rt, rb, h, segs, x, y, z, mat, rx = 0, ry = 0, rz = 0) {
  const m = new THREE.Mesh(new THREE.CylinderGeometry(rt, rb, h, segs), mat);
  m.position.set(x, y, z);
  m.rotation.set(rx, ry, rz);
  parent.add(m);
  return m;
}

function addCone(parent, r, h, segs, x, y, z, mat, rx = 0, ry = 0, rz = 0) {
  const m = new THREE.Mesh(new THREE.ConeGeometry(r, h, segs), mat);
  m.position.set(x, y, z);
  m.rotation.set(rx, ry, rz);
  parent.add(m);
  return m;
}

function createEmbers(count, spreadX, spreadY, spreadZ, colorHex, size = 0.09) {
  const geo = new THREE.BufferGeometry();
  const pos = new Float32Array(count * 3);
  const phases = new Float32Array(count);
  for (let i = 0; i < count; i++) {
    pos[i * 3] = (Math.random() - 0.5) * spreadX;
    pos[i * 3 + 1] = Math.random() * spreadY;
    pos[i * 3 + 2] = (Math.random() - 0.5) * spreadZ;
    phases[i] = Math.random() * Math.PI * 2;
  }
  geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  const mat = new THREE.PointsMaterial({
    color: colorHex,
    size,
    transparent: true,
    opacity: 0.85,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  });
  const pts = new THREE.Points(geo, mat);
  pts.userData = { basePos: pos.slice(), phases, spreadY };
  return pts;
}

function animateEmbers(pts, t, speedY = 0.65) {
  const arr = pts.geometry.attributes.position.array;
  const { basePos, phases, spreadY } = pts.userData;
  for (let i = 0; i < phases.length; i++) {
    const p = phases[i];
    arr[i * 3] = basePos[i * 3] + Math.sin(t * 0.8 + p) * 0.25;
    arr[i * 3 + 1] = (basePos[i * 3 + 1] + t * speedY) % spreadY;
    arr[i * 3 + 2] = basePos[i * 3 + 2] + Math.cos(t * 0.7 + p) * 0.25;
  }
  pts.geometry.attributes.position.needsUpdate = true;
}

function addCandleCluster(parent, x, y, z) {
  const g = new THREE.Group();
  g.position.set(x, y, z);
  const wax = matStd(0xe6d9be, 0.7, 0.05);
  const flameMat = matStd(0xffb848, 0.2, 0.0, 0xffaa30, 2.4);
  const specs = [
    [-0.14, 0.26, 0.06],
    [0.08, 0.36, -0.05],
    [0.18, 0.20, 0.10],
  ];
  for (const [cx, h, cz] of specs) {
    addCyl(g, 0.05, 0.06, h, 6, cx, h * 0.5, cz, wax);
    addCone(g, 0.04, 0.13, 5, cx, h + 0.07, cz, flameMat);
  }
  const light = new THREE.PointLight(0xffa43c, 16, 14, 1.3);
  light.position.set(0, 0.55, 0);
  g.add(light);
  parent.add(g);
  return light;
}

// ============================================================================
// CONSTRUCTORES DE LAS 8 ESCENAS 3D (MUNDOS REALES, CERO VACÍO NEGRO)
// ============================================================================
const animHooks = [];

function buildScene1Pacto() {
  const g = new THREE.Group();
  const stoneDark = matStd(0x1f1d27, 0.92, 0.08);
  const stoneMid = matStd(0x2e2b38, 0.88, 0.1);
  const goldGlow = matStd(0xf5c85c, 0.3, 0.6, 0xffb838, 2.2);

  // Suelo de losas oscuras + columnas rotas de fondo
  addBox(g, 16, 0.4, 16, 0, -0.2, 0, stoneDark);
  for (let i = -3; i <= 3; i++) {
    addBox(g, 2.1, 0.06, 2.1, i * 2.2, 0.03, -2.5, stoneMid);
  }
  addCyl(g, 0.55, 0.68, 3.8, 8, -2.6, 1.9, -3.2, stoneMid, 0.08, 0, 0.14);
  addCyl(g, 0.52, 0.65, 2.6, 8, 2.8, 1.3, -2.8, stoneMid, -0.1, 0, -0.18);
  addBox(g, 1.8, 0.8, 1.2, -1.6, 0.4, -1.9, stoneDark, 0.1, 0.4, -0.1);
  addBox(g, 1.4, 0.6, 1.1, 1.9, 0.3, -1.6, stoneDark, -0.1, -0.5, 0.12);

  // Piedra Sagrada de Cantuña con runas doradas grabadas
  const stoneGroup = new THREE.Group();
  stoneGroup.position.set(0, 0.52, 0);
  const core = new THREE.Mesh(new THREE.DodecahedronGeometry(0.68, 0), matStd(0x3a3544, 0.85, 0.15));
  core.scale.set(1.25, 0.72, 1.05);
  stoneGroup.add(core);

  // Chacana / runa dorada grabada encima
  addBox(stoneGroup, 0.55, 0.08, 0.16, 0, 0.44, 0, goldGlow);
  addBox(stoneGroup, 0.16, 0.08, 0.55, 0, 0.44, 0, goldGlow);
  addBox(stoneGroup, 0.24, 0.09, 0.24, 0, 0.45, 0, matStd(0xffe69c, 0.2, 0.2, 0xffd258, 3.2), 0, Math.PI / 4, 0);
  g.add(stoneGroup);

  const keyLight = new THREE.PointLight(0xffb946, 4.5, 11, 1.6);
  keyLight.position.set(0, 1.5, 0.8);
  g.add(keyLight);

  const rimLight = new THREE.DirectionalLight(0x5a6fa8, 1.1);
  rimLight.position.set(-4, 6, -5);
  g.add(rimLight);
  g.add(new THREE.AmbientLight(0x1f1c2e, 0.9));

  const embers = createEmbers(110, 7, 5.5, 7, 0xffc858, 0.075);
  g.add(embers);

  animHooks.push((t, sid) => {
    if (sid !== 'pacto') return;
    keyLight.intensity = 4.2 + Math.sin(t * 4.5) * 0.7;
    stoneGroup.rotation.y = Math.sin(t * 0.4) * 0.14;
    animateEmbers(embers, t, 0.55);
  });
  return g;
}

function buildScene2Plaza() {
  const g = new THREE.Group();
  const cobble = matStd(0x272630, 0.92, 0.05);
  const stoneLight = matStd(0x4b4852, 0.85, 0.08);
  const wallCream = matStd(0xbfb4a2, 0.88, 0.05);
  const roofRed = matStd(0x5e2520, 0.85, 0.08);
  const woodDark = matStd(0x3a2418, 0.88, 0.08);
  const goldMat = matStd(0xd8a848, 0.35, 0.7, 0xffb840, 1.8);
  const warmGlow = matStd(0xffcc66, 0.2, 0.1, 0xffaa38, 2.6);

  // Adoquinado colonial
  addBox(g, 52, 0.4, 64, 0, -0.2, -10, cobble);

  // Fuente central de piedra
  addCyl(g, 2.8, 3.1, 0.7, 10, 0, 0.35, 6, stoneLight);
  addCyl(g, 2.3, 2.3, 0.15, 10, 0, 0.65, 6, matStd(0x1c4a62, 0.2, 0.3, 0x164458, 0.5));
  addCyl(g, 0.45, 0.65, 2.0, 8, 0, 1.4, 6, stoneLight);
  addCyl(g, 1.2, 0.4, 0.45, 8, 0, 2.35, 6, stoneLight);

  // Cantuña (poncho carmesí + sombrero oscuro) junto al Tablero de Misiones 3D
  const cantuna = new THREE.Group();
  cantuna.position.set(-4.6, 0, 10.5);
  cantuna.rotation.y = 0.55;
  addCyl(cantuna, 0.36, 0.48, 1.35, 7, 0, 0.68, 0, matStd(0x2d231e, 0.9));
  addCone(cantuna, 0.72, 1.15, 7, 0, 1.45, 0, matStd(0x8e2022, 0.85)); // Poncho andino rojo
  addCyl(cantuna, 0.25, 0.25, 0.45, 7, 0, 2.1, 0, matStd(0xb5805d, 0.75)); // Rostro
  addCyl(cantuna, 0.62, 0.62, 0.1, 8, 0, 2.36, 0, matStd(0x281e1a, 0.9)); // Ala sombrero
  addCyl(cantuna, 0.32, 0.38, 0.34, 8, 0, 2.55, 0, matStd(0x281e1a, 0.9));
  g.add(cantuna);

  // Tablero de Misiones colonial
  const board = new THREE.Group();
  board.position.set(-2.4, 0, 11.4);
  board.rotation.y = 0.35;
  addBox(board, 0.2, 2.7, 0.2, -1.0, 1.35, 0, woodDark);
  addBox(board, 0.2, 2.7, 0.2, 1.0, 1.35, 0, woodDark);
  addBox(board, 2.1, 1.4, 0.14, 0, 1.65, 0, matStd(0x523420, 0.88));
  addBox(board, 2.5, 0.16, 0.95, 0, 2.72, 0.2, roofRed, 0.35);
  addBox(board, 2.5, 0.16, 0.95, 0, 2.72, -0.2, roofRed, -0.35);
  // Pergaminos clavados
  for (const [px, py, rot] of [[-0.55, 1.85, 0.08], [0.05, 1.88, -0.05], [0.6, 1.78, 0.06], [-0.25, 1.32, -0.07]]) {
    addBox(board, 0.44, 0.52, 0.04, px, py, 0.09, matStd(0xe4d2a8, 0.85), 0, 0, rot);
  }
  addBox(board, 0.24, 0.34, 0.24, 0, 2.42, 0.55, warmGlow);
  const bLight = new THREE.PointLight(0xffb44c, 3.2, 12, 1.7);
  bLight.position.set(0, 2.35, 0.8);
  board.add(bLight);
  g.add(board);

  // Faroles coloniales cálidos
  for (const [lx, lz] of [[-7.2, 7.5], [7.2, 7.5], [-7.5, -2.5], [7.5, -2.5], [-6.5, -12], [6.5, -12]]) {
    addCyl(g, 0.11, 0.18, 4.2, 6, lx, 2.1, lz, matStd(0x1f2128, 0.5, 0.7));
    addBox(g, 0.45, 0.6, 0.45, lx, 4.35, lz, warmGlow);
    const pl = new THREE.PointLight(0xffa83c, 3.2, 16, 1.7);
    pl.position.set(lx, 4.35, lz);
    g.add(pl);
  }

  // Casas coloniales laterales con balcones y ventanas cálidas
  for (const side of [-1, 1]) {
    for (let i = 0; i < 3; i++) {
      const z = 8 - i * 9.5;
      addBox(g, 6.5, 6.2, 8.2, side * 14.5, 3.1, z, wallCream);
      addCone(g, 5.4, 2.4, 4, side * 14.5, 7.3, z, roofRed, 0, Math.PI / 4, 0);
      addBox(g, 0.8, 0.2, 4.6, side * 11.0, 3.4, z, woodDark);
      addBox(g, 0.15, 1.4, 1.0, side * 11.2, 4.3, z - 1.5, warmGlow);
      addBox(g, 0.15, 1.4, 1.0, side * 11.2, 4.3, z + 1.5, warmGlow);
    }
  }

  // MAJESTUOSA FACHADA NEOGÓTICA DE LA BASÍLICA (al fondo Z = -22)
  const bas = new THREE.Group();
  bas.position.set(0, 0, -22);
  addBox(bas, 18, 15, 8, 0, 7.5, 0, stoneLight);
  // Torres gemelas neogóticas altísimas
  for (const s of [-1, 1]) {
    addBox(bas, 4.8, 25, 4.8, s * 6.8, 12.5, 1.2, stoneLight);
    addCone(bas, 3.1, 11.5, 4, s * 6.8, 30.5, 1.2, matStd(0x3a3846, 0.75, 0.2), 0, Math.PI / 4, 0);
    // Ventanas lancetas iluminadas
    addBox(bas, 1.0, 4.5, 0.3, s * 6.8, 16.5, 3.7, warmGlow);
    addBox(bas, 1.0, 3.5, 0.3, s * 6.8, 10.5, 3.7, warmGlow);
  }
  // Aguja central + rosetón dorado luminoso
  addCone(bas, 2.2, 8.5, 6, 0, 19.2, 0.6, matStd(0x3a3846, 0.75, 0.2));
  addCyl(bas, 2.55, 2.55, 0.35, 16, 0, 10.6, 4.1, goldMat, Math.PI / 2, 0, 0);
  addCyl(bas, 2.05, 2.05, 0.42, 16, 0, 10.6, 4.12, warmGlow, Math.PI / 2, 0, 0);
  // Portón central y escalinatas
  addBox(bas, 4.4, 6.2, 0.8, 0, 3.1, 4.1, woodDark);
  addBox(bas, 12, 0.45, 3.5, 0, 0.22, 5.8, stoneLight);
  addBox(bas, 10, 0.45, 2.4, 0, 0.65, 5.2, stoneLight);
  const roseLight = new THREE.PointLight(0xffbe52, 8.5, 36, 1.4);
  roseLight.position.set(0, 12, 8);
  bas.add(roseLight);
  g.add(bas);

  // Luz lunar azulada andina
  const moon = new THREE.DirectionalLight(0x7ca2e8, 1.25);
  moon.position.set(14, 28, 18);
  g.add(moon);
  g.add(new THREE.AmbientLight(0x283254, 0.95));

  const dust = createEmbers(120, 26, 22, 34, 0xffd584, 0.08);
  dust.position.set(0, 0, -4);
  g.add(dust);
  animHooks.push((t, sid) => {
    if (sid !== 'plaza') return;
    animateEmbers(dust, t, 0.35);
  });
  return g;
}

function buildScene3Nave() {
  const g = new THREE.Group();
  const stone = matStd(0x2c2934, 0.88, 0.1);
  const marble = matStd(0x1f1e28, 0.65, 0.2);
  const wood = matStd(0x4a2f1e, 0.85, 0.08);
  const vitralColors = [0xe89c32, 0xc83242, 0x3888e0];

  // Suelo de nave + muros + techo abovedado
  addBox(g, 20, 0.4, 42, 0, -0.2, -10, marble);
  addBox(g, 0.8, 22, 42, -10, 11, -10, stone);
  addBox(g, 0.8, 22, 42, 10, 11, -10, stone);
  addBox(g, 20.8, 0.8, 42, 0, 22, -10, stone);
  addBox(g, 20.8, 22, 0.8, 0, 11, -31, stone);

  // Columnas góticas, arcos, bancas y vitrales luminosos
  for (let i = 0; i < 6; i++) {
    const z = 4 - i * 6.2;
    for (const s of [-1, 1]) {
      addCyl(g, 0.55, 0.68, 21, 8, s * 6.2, 10.5, z, stone);
      // Vitral de colores en pared
      const vMat = matStd(vitralColors[i % 3], 0.2, 0.1, vitralColors[i % 3], 2.2);
      addBox(g, 0.2, 5.2, 1.8, s * 9.5, 9.5, z, vMat);
    }
    // Arco superior
    addBox(g, 13.2, 0.9, 0.9, 0, 20.2, z, stone);
    // Bancas de madera
    if (i < 4) {
      addBox(g, 3.6, 0.85, 0.7, -3.4, 0.42, z, wood);
      addBox(g, 3.6, 0.85, 0.7, 3.4, 0.42, z, wood);
    }
    addCandleCluster(g, -4.6, 0.0, z + 1.2);
    addCandleCluster(g, 4.6, 0.0, z + 1.2);
  }

  // 2.º Piso (Galerías laterales)
  addBox(g, 3.8, 0.5, 38, -7.8, 8.2, -10, stone);
  addBox(g, 3.8, 0.5, 38, 7.8, 8.2, -10, stone);

  // 3.º Piso (Puente de madera bajo los arcos góticos)
  addBox(g, 3.4, 0.45, 36, 0, 14.5, -10, wood);
  for (let z = 4; z >= -26; z -= 3) {
    addBox(g, 0.14, 1.1, 0.14, -1.55, 15.2, z, wood);
    addBox(g, 0.14, 1.1, 0.14, 1.55, 15.2, z, wood);
  }
  addBox(g, 0.12, 0.12, 36, -1.55, 15.7, -10, wood);
  addBox(g, 0.12, 0.12, 36, 1.55, 15.7, -10, wood);

  // Gran rosetón luminoso al fondo del altar
  addCyl(g, 3.4, 3.4, 0.3, 16, 0, 14.5, -30.4, matStd(0xffc858, 0.2, 0.2, 0xffaa30, 2.6), Math.PI / 2, 0, 0);
  const altarLight = new THREE.PointLight(0xffb448, 8.0, 42, 1.3);
  altarLight.position.set(0, 14, -26);
  g.add(altarLight);
  g.add(new THREE.AmbientLight(0x28233a, 1.0));

  const embers = createEmbers(120, 16, 20, 34, 0xffcf78, 0.08);
  embers.position.set(0, 0, -10);
  g.add(embers);
  animHooks.push((t, sid) => {
    if (sid !== 'nave') return;
    animateEmbers(embers, t, 0.42);
  });
  return g;
}

function buildScene4Espiritus() {
  const g = new THREE.Group();
  const stone = matStd(0x24212e, 0.9, 0.1);
  addBox(g, 24, 0.4, 24, 0, -0.2, 0, stone);
  for (const s of [-1, 1]) {
    addCyl(g, 0.6, 0.72, 14, 8, s * 6.5, 7, -4.5, stone);
    addCyl(g, 0.6, 0.72, 14, 8, s * 6.5, 7, 3.5, stone);
  }
  addCandleCluster(g, -4.2, 0, -1.8);
  addCandleCluster(g, 4.2, 0, -1.8);

  // --- ENEMIGO 1: AYA HUMA (izquierda X = -2.2) ---
  const aya = new THREE.Group();
  aya.position.set(-2.2, 0, 0.5);
  aya.rotation.y = 0.25;
  addCone(aya, 0.85, 2.3, 7, 0, 1.15, 0, matStd(0x22202a, 0.9)); // Túnica desgarrada
  addBox(aya, 1.15, 1.1, 0.68, 0, 2.35, 0, matStd(0x56545e, 0.6, 0.4)); // Torso blindado
  addBox(aya, 0.58, 0.68, 0.58, 0, 3.22, 0, matStd(0x16141c, 0.7)); // Cabeza
  // Ojos ámbar + halo de hierro
  addBox(aya, 0.14, 0.07, 0.06, -0.13, 3.25, 0.3, matStd(0xffaa28, 0.1, 0, 0xffaa28, 3.5));
  addBox(aya, 0.14, 0.07, 0.06, 0.13, 3.25, 0.3, matStd(0xffaa28, 0.1, 0, 0xffaa28, 3.5));
  const halo = new THREE.Mesh(new THREE.TorusGeometry(0.62, 0.06, 6, 12), matStd(0x464852, 0.4, 0.8));
  halo.position.set(0, 3.45, -0.18);
  aya.add(halo);
  // Brazo armado + Espadón
  const ayaArm = new THREE.Group();
  ayaArm.position.set(0.75, 2.65, 0.1);
  addBox(ayaArm, 0.32, 1.15, 0.32, 0.1, -0.45, 0.2, matStd(0x40424c, 0.5, 0.6), -0.7);
  addBox(ayaArm, 0.14, 2.9, 0.08, 0.15, 0.4, 0.85, matStd(0x7c8290, 0.3, 0.85), -0.4);
  aya.add(ayaArm);
  // Destello amarillo telegrafiado (Parry!)
  const parryFlash = new THREE.Mesh(new THREE.OctahedronGeometry(0.45, 0), matStd(0xffe066, 0.1, 0, 0xffd23a, 4.5));
  parryFlash.position.set(0.95, 3.85, 0.9);
  parryFlash.scale.setScalar(0.001);
  aya.add(parryFlash);
  const parryLight = new THREE.PointLight(0xffd23a, 0, 12);
  parryLight.position.copy(parryFlash.position);
  aya.add(parryLight);
  g.add(aya);

  // --- ENEMIGO 2: BELLA AURORA + 2 ESQUELETOS INVOCADOS (derecha X = 2.4) ---
  const aurora = new THREE.Group();
  aurora.position.set(2.4, 0, -0.4);
  aurora.rotation.y = -0.35;
  addCone(aurora, 0.78, 2.4, 8, 0, 1.2, 0, matStd(0x1b1822, 0.92)); // Túnica carbón
  addBox(aurora, 0.72, 0.95, 0.48, 0, 2.25, 0, matStd(0x221e2b, 0.9));
  addCyl(aurora, 0.24, 0.26, 0.52, 8, 0, 2.95, 0, matStd(0xb4aab0, 0.65)); // Rostro pálido
  // Cuernos oscuros + velo
  addCone(aurora, 0.08, 0.58, 5, -0.22, 3.35, -0.04, matStd(0x463e3c, 0.8), 0, 0, 0.32);
  addCone(aurora, 0.08, 0.58, 5, 0.22, 3.35, -0.04, matStd(0x463e3c, 0.8), 0, 0, -0.32);
  // Báculo con cráneo verde espectral
  const staff = new THREE.Group();
  staff.position.set(0.68, 2.0, 0.25);
  addCyl(staff, 0.05, 0.06, 3.3, 6, 0, 0, 0, matStd(0x3a2a22, 0.85));
  addBox(staff, 0.34, 0.38, 0.34, 0, 1.75, 0, matStd(0xc6beb0, 0.75));
  addBox(staff, 0.2, 0.1, 0.38, 0, 1.78, 0.02, matStd(0x48ff92, 0.1, 0, 0x48ff92, 3.5));
  aurora.add(staff);

  // Aura violeta de invocación en el suelo
  const auraRing = new THREE.Mesh(
    new THREE.RingGeometry(1.1, 2.1, 24),
    new THREE.MeshBasicMaterial({ color: 0xa442ff, side: THREE.DoubleSide, transparent: true, opacity: 0.0, blending: THREE.AdditiveBlending })
  );
  auraRing.rotation.x = -Math.PI / 2;
  auraRing.position.set(0, 0.06, 0);
  aurora.add(auraRing);
  const auraLight = new THREE.PointLight(0xa442ff, 0.5, 12);
  auraLight.position.set(0, 1.2, 0.5);
  aurora.add(auraLight);

  // 2 Esqueletos invocados surgiendo de las sombras
  const skels = [];
  for (const side of [-1, 1]) {
    const sk = new THREE.Group();
    sk.position.set(side * 1.45, -1.6, 0.95);
    const bone = matStd(0xd8d0be, 0.8);
    addBox(sk, 0.45, 0.9, 0.28, 0, 1.35, 0, bone); // Costillas
    addBox(sk, 0.36, 0.38, 0.36, 0, 2.05, 0, bone); // Cráneo
    addBox(sk, 0.22, 0.08, 0.38, 0, 2.08, 0.02, matStd(0xb464ff, 0.1, 0, 0xb464ff, 3.5)); // Ojos violeta
    addCyl(sk, 0.07, 0.07, 0.9, 5, -0.14, 0.45, 0, bone);
    addCyl(sk, 0.07, 0.07, 0.9, 5, 0.14, 0.45, 0, bone);
    addBox(sk, 0.08, 1.25, 0.06, 0.38, 1.35, 0.35, matStd(0x6e4838, 0.7, 0.5), -0.4); // Espada oxidada
    aurora.add(sk);
    skels.push(sk);
  }
  g.add(aurora);

  g.add(new THREE.AmbientLight(0x2c2440, 1.1));
  const rim = new THREE.DirectionalLight(0x8894d8, 1.2);
  rim.position.set(0, 10, 6);
  g.add(rim);

  const embers = createEmbers(100, 12, 7, 10, 0xc878ff, 0.075);
  g.add(embers);

  animHooks.push((t, sid) => {
    if (sid !== 'espiritus') return;
    const localT = t - 21.0;
    // Destello Parry de Aya Huma exactamente en t=23.0 (localT=2.0)
    const pf = Math.exp(-Math.pow((localT - 2.0) / 0.42, 2));
    parryFlash.scale.setScalar(0.01 + pf * 0.58);
    parryFlash.rotation.y = t * 4.5;
    parryLight.intensity = pf * 28.0;
    ayaArm.rotation.x = -0.35 - pf * 0.75;

    // Invocación de Bella Aurora a partir de localT=4.3 (t=25.3)
    const sumProg = smoothstep((localT - 4.2) / 1.5);
    auraRing.material.opacity = sumProg * (0.55 + Math.sin(t * 7) * 0.15);
    auraRing.rotation.z = t * 1.2;
    auraLight.intensity = 0.6 + sumProg * 5.2;
    staff.position.y = 2.0 + sumProg * 0.55;
    for (const sk of skels) {
      sk.position.y = lerp(-1.8, 0.0, sumProg);
    }
    animateEmbers(embers, t, 0.5);
  });
  return g;
}

function buildScene5Tunda() {
  const g = new THREE.Group();
  const stoneDark = matStd(0x221b1e, 0.88, 0.12);
  const goldMat = matStd(0xe4b244, 0.3, 0.75, 0xffaa28, 1.3);
  const crimsonMat = matStd(0x7c1822, 0.72, 0.2);

  // Cámara circular de la Torre Dorada
  addCyl(g, 11.5, 11.5, 0.4, 24, 0, -0.2, 0, stoneDark);
  // Anillo dorado central en el piso
  const ring = new THREE.Mesh(new THREE.RingGeometry(3.4, 4.1, 32), matStd(0xf2c24c, 0.3, 0.7, 0xffb428, 1.5));
  ring.rotation.x = -Math.PI / 2;
  ring.position.y = 0.03;
  g.add(ring);

  // Columnas en círculo + velas
  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2;
    const x = Math.sin(a) * 9.6;
    const z = Math.cos(a) * 9.6;
    addCyl(g, 0.55, 0.68, 13, 8, x, 6.5, z, stoneDark);
    if (i !== 0) addCandleCluster(g, Math.sin(a) * 6.5, 0, Math.cos(a) * 6.5);
  }

  // Reja/puerta sellada que se abre con destello dorado (Z = 7.6)
  const gate = new THREE.Group();
  gate.position.set(0, 0, 7.6);
  for (let i = -3; i <= 3; i++) {
    addCyl(gate, 0.09, 0.09, 6.2, 6, i * 0.62, 3.1, 0, matStd(0x36343d, 0.4, 0.85));
  }
  addBox(gate, 4.4, 0.3, 0.25, 0, 5.8, 0, goldMat);
  g.add(gate);
  const keyBurst = new THREE.PointLight(0xffd250, 0, 18);
  keyBurst.position.set(0, 3.2, 7.6);
  g.add(keyBurst);

  // LA TUNDA — ACECHADORA CARMESÍ (Nvl 22) al fondo de la cámara (Z = -4.2)
  const tunda = new THREE.Group();
  tunda.position.set(0, 0, -4.2);
  addCone(tunda, 1.05, 3.2, 8, 0, 1.6, 0, matStd(0x281218, 0.85));
  addBox(tunda, 1.15, 1.45, 0.65, 0, 3.35, 0, crimsonMat);
  addCyl(tunda, 0.34, 0.38, 0.68, 8, 0, 4.35, 0, matStd(0x5a1822, 0.7));
  // Corona de cuernos curvos
  for (const s of [-1, 1]) {
    addCone(tunda, 0.12, 1.15, 5, s * 0.38, 4.95, -0.05, matStd(0x1c1216, 0.7), -0.2, 0, -s * 0.42);
    // 4 brazos con garras
    addBox(tunda, 0.24, 1.55, 0.24, s * 0.92, 3.45, 0.35, crimsonMat, -0.5, 0, s * 0.35);
    addBox(tunda, 0.20, 1.35, 0.20, s * 1.12, 2.95, -0.15, matStd(0x36141a, 0.8), 0.3, 0, s * 0.55);
  }
  // Ojos carmesí brillantes
  addBox(tunda, 0.14, 0.08, 0.08, -0.14, 4.42, 0.36, matStd(0xff3448, 0.1, 0, 0xff2438, 4.0));
  addBox(tunda, 0.14, 0.08, 0.08, 0.14, 4.42, 0.36, matStd(0xff3448, 0.1, 0, 0xff2438, 4.0));
  // Cola articulada de 3 segmentos
  const tail = new THREE.Group();
  tail.position.set(0, 1.5, -0.55);
  addCyl(tail, 0.16, 0.10, 1.8, 6, 0, -0.4, -0.8, crimsonMat, 1.1);
  addCyl(tail, 0.10, 0.05, 1.7, 6, 0.2, -0.9, -2.0, matStd(0x46121a, 0.8), 1.3);
  tunda.add(tail);
  g.add(tunda);

  const domeLight = new THREE.PointLight(0xffb442, 6.5, 28, 1.4);
  domeLight.position.set(0, 10.5, 0);
  g.add(domeLight);
  const crimsonRim = new THREE.PointLight(0xff2840, 4.2, 16);
  crimsonRim.position.set(0, 4.5, -6.5);
  g.add(crimsonRim);
  g.add(new THREE.AmbientLight(0x361e1c, 1.0));

  const embers = createEmbers(120, 16, 10, 16, 0xff9a3c, 0.08);
  g.add(embers);

  animHooks.push((t, sid) => {
    if (sid !== 'tunda') return;
    const localT = t - 29.0;
    const open = smoothstep((localT - 0.35) / 1.45);
    gate.position.y = open * 6.5;
    const burst = Math.exp(-Math.pow((localT - 0.55) / 0.45, 2));
    keyBurst.intensity = burst * 12.0;
    tunda.position.z = lerp(-4.5, -1.6, smoothstep((localT - 1.5) / 4.2));
    tail.rotation.y = Math.sin(t * 3.2) * 0.42;
    animateEmbers(embers, t, 0.55);
  });
  return g;
}

function buildScene6Catacumbas() {
  const g = new THREE.Group();
  const darkRock = matStd(0x141b29, 0.9, 0.1);
  const blueIce = matStd(0x1d3f66, 0.55, 0.25, 0x164a84, 0.85);
  const redRune = matStd(0xe82434, 0.2, 0.1, 0xff1e32, 3.0);
  const goldHalo = matStd(0xffc038, 0.2, 0.5, 0xffb428, 2.8);

  // Pasillo abovedado + riachuelo oscuro + Salón del Trono Azul
  addBox(g, 18, 0.4, 42, 0, -0.2, -8, darkRock);
  // Riachuelo central reflejando luz azulada
  addBox(g, 3.2, 0.12, 26, 0, 0.02, 2, matStd(0x0d3654, 0.18, 0.4, 0x0c3456, 0.6));
  for (let i = 0; i < 6; i++) {
    const z = 10 - i * 5.8;
    for (const s of [-1, 1]) {
      addCyl(g, 0.65, 0.8, 12, 7, s * 6.8, 6, z, darkRock);
      // Runas rojas en paredes
      addBox(g, 0.12, 1.4, 0.18, s * 6.1, 3.2, z, redRune);
      addBox(g, 0.12, 0.18, 0.9, s * 6.1, 3.2, z, redRune);
    }
    addCandleCluster(g, -3.4, 0, z);
    addCandleCluster(g, 3.4, 0, z);
  }

  // Trono Azul Gélido al fondo (Z = -19)
  addBox(g, 8.5, 1.2, 6.5, 0, 0.6, -19, blueIce);
  addBox(g, 5.2, 7.6, 1.2, 0, 4.8, -21.2, blueIce);
  addBox(g, 3.2, 1.8, 2.6, 0, 2.1, -19.2, darkRock);

  // JEFE DE LAS CATACUMBAS — IWIA (Nvl 25, colosal, 6 brazos, aureola dorada, espada oscura)
  const iwia = new THREE.Group();
  iwia.position.set(0, 1.2, -17.4);
  addCone(iwia, 1.45, 3.8, 8, 0, 1.9, 0, matStd(0x181720, 0.9));
  addBox(iwia, 2.2, 2.4, 1.15, 0, 4.3, 0, matStd(0x8c8794, 0.72, 0.18)); // Torso cenizo musculoso
  addBox(iwia, 0.85, 0.95, 0.85, 0, 6.05, 0, matStd(0x7c7886, 0.7));
  // Cuernos + Aureola dorada flotante
  addCone(iwia, 0.18, 1.45, 5, -0.52, 6.85, 0, matStd(0x1c1a24, 0.7), 0, 0, 0.35);
  addCone(iwia, 0.18, 1.45, 5, 0.52, 6.85, 0, matStd(0x1c1a24, 0.7), 0, 0, -0.35);
  const halo = new THREE.Mesh(new THREE.TorusGeometry(1.55, 0.12, 8, 24), goldHalo);
  halo.position.set(0, 6.45, -0.65);
  iwia.add(halo);
  // 6 Brazos (2 principales + 4 rituales)
  for (const s of [-1, 1]) {
    addBox(iwia, 0.45, 2.4, 0.45, s * 1.55, 4.4, 0.35, matStd(0x888390, 0.72), -0.35, 0, s * 0.25);
    addBox(iwia, 0.34, 1.8, 0.34, s * 1.25, 3.7, 0.85, matStd(0x787482, 0.75), -0.9, 0, -s * 0.4);
    addBox(iwia, 0.34, 2.0, 0.34, s * 1.95, 5.3, -0.35, matStd(0x787482, 0.75), 0.35, 0, s * 0.65);
  }
  // Espada colosal de obsidiana
  addBox(iwia, 0.38, 6.2, 0.14, 1.95, 3.2, 1.2, matStd(0x1e1d26, 0.3, 0.85, 0x3b86ff, 0.6), -0.2);
  g.add(iwia);

  const throneLight = new THREE.PointLight(0x3a9cff, 9.5, 38, 1.3);
  throneLight.position.set(0, 9.5, -14.5);
  g.add(throneLight);
  const haloLight = new THREE.PointLight(0xffb838, 5.0, 18);
  haloLight.position.set(0, 7.6, -17.5);
  g.add(haloLight);
  g.add(new THREE.AmbientLight(0x182a48, 1.0));

  const mist = createEmbers(140, 16, 10, 32, 0x62b8ff, 0.12);
  mist.position.set(0, 0, -8);
  g.add(mist);

  animHooks.push((t, sid) => {
    if (sid !== 'catacumbas') return;
    halo.rotation.z = t * 0.6;
    iwia.position.y = 1.2 + Math.sin(t * 1.6) * 0.12;
    animateEmbers(mist, t, 0.28);
  });
  return g;
}

function buildScene7ForjaYAbismo() {
  const g = new THREE.Group();
  const darkStone = matStd(0x1c202a, 0.88, 0.12);
  const goldMat = matStd(0xe8b648, 0.28, 0.82, 0xffaa28, 0.9);
  const steelMat = matStd(0xcad4e4, 0.22, 0.9, 0x80a8ff, 0.35);
  const cyanMat = matStd(0x78f0e2, 0.15, 0.2, 0x5ae8d8, 2.8);

  // --- MITAD A (Z = 14): PEDESTAL HEROICO DE FORJA (ARMAS Y ARMADURA 1.0 -> 5.0) ---
  const forgeGroup = new THREE.Group();
  forgeGroup.position.set(0, 0, 14);
  addCyl(forgeGroup, 4.5, 5.2, 0.6, 12, 0, 0.3, 0, darkStone);
  addCyl(forgeGroup, 2.2, 2.6, 0.45, 10, 0, 0.8, 0, matStd(0x2c2834, 0.7, 0.3));
  // Arma 1: Espada del Cóndor Carmesí (centro)
  const heroRack = new THREE.Group();
  heroRack.position.set(0, 2.8, 0);
  addBox(heroRack, 0.22, 3.6, 0.08, 0, 0.6, 0, steelMat);
  addBox(heroRack, 1.35, 0.24, 0.18, 0, -0.9, 0, goldMat);
  addBox(heroRack, 0.14, 0.85, 0.14, 0, -1.4, 0, matStd(0x6e1824, 0.8));
  addBox(heroRack, 0.26, 0.26, 0.26, 0, -0.9, 0.12, matStd(0xe61c34, 0.1, 0, 0xe61c34, 3.0));
  // Arma 2: Filo del Pacto (izquierda)
  addBox(heroRack, 0.26, 3.1, 0.1, -1.65, 0.25, -0.35, matStd(0x282630, 0.6, 0.5, 0xff5a18, 1.6), 0, 0.25, 0.18);
  // Coraza de la Basílica (derecha)
  addBox(heroRack, 1.15, 1.45, 0.65, 1.65, 0.15, -0.35, matStd(0x3a4864, 0.35, 0.8, 0x4888e8, 0.45), 0, -0.25, 0);
  addBox(heroRack, 0.45, 0.42, 0.52, 1.1, 0.68, -0.35, goldMat);
  addBox(heroRack, 0.45, 0.42, 0.52, 2.2, 0.68, -0.35, goldMat);
  forgeGroup.add(heroRack);
  const fLight = new THREE.PointLight(0xffb848, 7.5, 16);
  fLight.position.set(0, 3.5, 2.5);
  forgeGroup.add(fLight);
  g.add(forgeGroup);

  // --- MITAD B (Z = -8 -> -44): ANCIANO GUARDIÁN + CASCADA EN ESPIRAL + CIUDAD SUBTERRÁNEA BAJO QUITO ---
  // Mirador de piedra
  addBox(g, 16, 1.2, 16, 0, -0.6, -8, darkStone);

  // Anciano Guardián (escala 1.15x, capucha profunda, barba blanca, ojos celeste-dorado, báculo con cristal rotativo)
  const guardian = new THREE.Group();
  guardian.position.set(0, 0, -6.5);
  addCone(guardian, 1.05, 3.2, 8, 0, 1.6, 0, matStd(0x16141e, 0.92));
  addCone(guardian, 1.22, 1.65, 8, 0, 2.95, 0, matStd(0x1e1d2c, 0.9));
  addBox(guardian, 1.15, 0.16, 0.55, 0, 2.85, 0.55, goldMat); // Franja andina
  addBox(guardian, 0.72, 0.95, 0.78, 0, 3.95, 0, matStd(0x14121b, 0.92)); // Capucha profunda
  addCone(guardian, 0.34, 1.15, 6, 0, 3.15, 0.48, matStd(0xe4e2de, 0.85), Math.PI); // Barba blanca larga
  addBox(guardian, 0.12, 0.06, 0.06, -0.14, 3.95, 0.40, cyanMat);
  addBox(guardian, 0.12, 0.06, 0.06, 0.14, 3.95, 0.40, cyanMat);
  // Báculo con cristal solar flotante
  addCyl(guardian, 0.07, 0.08, 4.8, 6, 1.15, 2.4, 0.55, matStd(0x3a2418, 0.85));
  const staffCrystal = new THREE.Mesh(new THREE.OctahedronGeometry(0.36, 0), cyanMat);
  staffCrystal.position.set(1.15, 5.15, 0.55);
  guardian.add(staffCrystal);
  const staffHalo = new THREE.Mesh(new THREE.TorusGeometry(0.62, 0.06, 6, 16), goldMat);
  staffHalo.position.copy(staffCrystal.position);
  guardian.add(staffHalo);
  const sLight = new THREE.PointLight(0x78f0e2, 5.5, 16);
  sLight.position.copy(staffCrystal.position);
  guardian.add(sLight);
  g.add(guardian);

  // 2 Braseros de piedra encendidos flanqueando al Anciano
  for (const s of [-1, 1]) {
    addBox(g, 1.6, 2.2, 1.6, s * 4.4, 1.1, -9.2, darkStone);
    addBox(g, 1.2, 0.35, 1.2, s * 4.4, 2.3, -9.2, matStd(0xff8424, 0.2, 0, 0xff7a18, 3.2));
    const bl = new THREE.PointLight(0xff9834, 5.5, 18);
    bl.position.set(s * 4.4, 3.0, -9.2);
    g.add(bl);
  }

  // CIUDAD SUBTERRÁNEA BAJO QUITO (pirámide escalonada, puentes, río turquesa, cascada y rayos dorados)
  const city = new THREE.Group();
  city.position.set(0, -10, -34);
  // Lago/río subterráneo turquesa
  addBox(city, 56, 0.5, 48, 0, 0, 0, matStd(0x0f4e64, 0.2, 0.35, 0x0e4458, 0.8));
  // Gran templo escalonado andino al centro
  for (let lv = 0; lv < 5; lv++) {
    const w = 13.5 - lv * 2.2;
    addBox(city, w, 1.9, w, 0, 1.0 + lv * 1.9, -6, darkStone);
    addBox(city, w + 0.15, 0.2, w + 0.15, 0, 1.9 + lv * 1.9, -6, goldMat);
  }
  // Torres laterales + puentes de piedra iluminados
  for (const s of [-1, 1]) {
    addBox(city, 6.2, 9.5, 6.2, s * 13.5, 4.7, -2, darkStone);
    addBox(city, 6.4, 0.3, 6.4, s * 13.5, 9.5, -2, goldMat);
  }
  addBox(city, 22, 0.8, 3.2, 0, 3.8, 6.5, darkStone);
  addBox(city, 3.2, 0.8, 18, 0, 3.8, 12.0, darkStone);

  // Cascada luminosa cayendo por el acantilado izquierdo
  const wf = new THREE.Mesh(
    new THREE.CylinderGeometry(2.6, 3.4, 24, 12, 1, true),
    new THREE.MeshBasicMaterial({ color: 0x8ee6f5, transparent: true, opacity: 0.52, side: THREE.DoubleSide })
  );
  wf.position.set(-14.5, 11.5, -10);
  city.add(wf);

  // Rayos de luz dorada (god-rays) bajando desde la grieta del techo sobre el templo
  for (let i = 0; i < 3; i++) {
    const ray = new THREE.Mesh(
      new THREE.ConeGeometry(4.2 + i * 1.6, 28, 12, 1, true),
      new THREE.MeshBasicMaterial({
        color: 0xffd272,
        transparent: true,
        opacity: 0.11,
        side: THREE.DoubleSide,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      })
    );
    ray.position.set((i - 1) * 2.5, 16, -6);
    city.add(ray);
  }
  const sunBeam = new THREE.PointLight(0xffcc62, 12.0, 56, 1.1);
  sunBeam.position.set(0, 18, -6);
  city.add(sunBeam);
  g.add(city);

  g.add(new THREE.AmbientLight(0x203244, 1.0));
  const embers = createEmbers(160, 30, 22, 48, 0xffd278, 0.11);
  embers.position.set(0, -4, -18);
  g.add(embers);

  animHooks.push((t, sid) => {
    if (sid !== 'forja') return;
    heroRack.rotation.y = t * 0.75;
    staffCrystal.rotation.y = t * 1.4;
    staffCrystal.rotation.x = t * 0.8;
    staffCrystal.position.y = 5.15 + Math.sin(t * 2.2) * 0.14;
    staffHalo.rotation.y = -t * 1.0;
    staffHalo.position.y = staffCrystal.position.y;
    animateEmbers(embers, t, 0.52);
  });
  return g;
}

function buildScene8Cierre() {
  const g = new THREE.Group();
  const goldMat = matStd(0xffc64c, 0.25, 0.5, 0xffb428, 2.8);
  const seal = new THREE.Mesh(new THREE.DodecahedronGeometry(0.95, 0), matStd(0x2c2432, 0.85, 0.2, 0xd83828, 0.9));
  seal.position.set(0, 1.2, 0);
  g.add(seal);

  const ring = new THREE.Mesh(new THREE.TorusGeometry(1.55, 0.06, 8, 28), goldMat);
  ring.position.copy(seal.position);
  g.add(ring);

  const burstLight = new THREE.PointLight(0xffb438, 6.0, 24);
  burstLight.position.set(0, 1.2, 1.5);
  g.add(burstLight);

  // Chispas doradas y carmesí de explosión + polvo lento final
  const goldSparks = createEmbers(140, 8, 8, 8, 0xffcf64, 0.09);
  const crimSparks = createEmbers(90, 7, 7, 7, 0xe83242, 0.085);
  g.add(goldSparks);
  g.add(crimSparks);
  g.add(new THREE.AmbientLight(0x16121e, 0.8));

  animHooks.push((t, sid) => {
    if (sid !== 'cierre') return;
    const localT = t - 51.0;
    // Impacto exacto en localT = 0.8s (t = 51.8s)
    const impact = smoothstep((localT - 0.72) / 0.35);
    seal.scale.setScalar(Math.max(0.001, 1.0 + impact * 1.4 - smoothstep((localT - 1.0) / 0.55) * 2.4));
    ring.scale.setScalar(1.0 + impact * 3.8);
    ring.material.opacity = Math.max(0, 1.0 - smoothstep((localT - 0.85) / 0.85));
    ring.material.transparent = true;
    burstLight.intensity = Math.exp(-Math.pow((localT - 0.82) / 0.38, 2)) * 22.0 + 1.5;
    animateEmbers(goldSparks, t, 0.38);
    animateEmbers(crimSparks, t, 0.46);
  });
  return g;
}

// ============================================================================
// CORE THREE.JS + CÁMARAS CINEMATOGRÁFICAS + ORBITA INTERACTIVA
// ============================================================================
const canvas = document.getElementById('gl-canvas');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance', preserveDrawingBuffer: true });
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.65;
renderer.outputColorSpace = THREE.SRGBColorSpace;

const camera = new THREE.PerspectiveCamera(56, 9 / 16, 0.1, 220);

const threeScenes = {
  pacto: buildScene1Pacto(),
  plaza: buildScene2Plaza(),
  nave: buildScene3Nave(),
  espiritus: buildScene4Espiritus(),
  tunda: buildScene5Tunda(),
  catacumbas: buildScene6Catacumbas(),
  forja: buildScene7ForjaYAbismo(),
  cierre: buildScene8Cierre(),
};

const rootScene = new THREE.Scene();
// Iluminación global nocturna andina cinematográfica (legibilidad 3D real en todos los escenarios)
const globalHemi = new THREE.HemisphereLight(0x88a4e0, 0x382c26, 1.45);
rootScene.add(globalHemi);
const globalKey = new THREE.DirectionalLight(0xffe0b2, 1.35);
globalKey.position.set(10, 22, 16);
rootScene.add(globalKey);
const globalRim = new THREE.DirectionalLight(0x6b8cff, 0.95);
globalRim.position.set(-14, 14, -18);
rootScene.add(globalRim);

Object.values(threeScenes).forEach((grp) => {
  grp.visible = false;
  // Escalar intensidad de PointLights a unidades físicas de Three.js r169 para brillo cálido real
  grp.traverse((obj) => {
    if (obj.isPointLight) {
      obj.intensity *= 4.2;
      obj.decay = 1.25;
    }
  });
  rootScene.add(grp);
});

// Trayectorias de cámara por escena (u in [0, 1]) -> { pos, look, fov }
function sampleSceneCamera(id, u) {
  const s = smoothstep(u);
  switch (id) {
    case 'pacto':
      return { pos: v3(lerp(-1.4, 0.3, s), lerp(2.2, 1.45, s), lerp(5.2, 2.35, s)), look: v3(0, 0.58, 0), fov: lerp(54, 46, s) };
    case 'plaza':
      return { pos: v3(lerp(-5.4, 0.2, s), lerp(4.2, 7.6, s), lerp(15.5, 4.2, s)), look: v3(lerp(-2.5, 0, s), lerp(2.0, 12.5, s), lerp(9.0, -21.0, s)), fov: lerp(58, 52, s) };
    case 'nave':
      return { pos: v3(lerp(0, 0.5, s), lerp(3.4, 16.2, s), lerp(11.0, -4.5, s)), look: v3(0, lerp(6.8, 14.8, s), -26.0), fov: 58 };
    case 'espiritus': {
      // 0..0.46 -> Aya Huma + destello Parry | 0.46..1.0 -> paneo hacia Bella Aurora + esqueletos
      const pan = smoothstep((u - 0.42) / 0.26);
      const ax = lerp(-2.2, 2.4, pan);
      return { pos: v3(ax + lerp(-1.2, 1.4, s), lerp(2.6, 3.1, s), lerp(6.2, 6.8, s)), look: v3(ax, 2.3, 0.0), fov: 54 };
    }
    case 'tunda':
      return { pos: v3(Math.sin(s * 0.7) * 1.4, lerp(3.4, 4.1, s), lerp(11.2, 4.2, s)), look: v3(0, 2.6, -2.5), fov: 56 };
    case 'catacumbas':
      return { pos: v3(Math.sin(s * 1.2) * 1.5, lerp(2.6, 5.8, s), lerp(12.0, -6.5, s)), look: v3(0, lerp(2.8, 5.2, s), -18.5), fov: 58 };
    case 'forja': {
      if (u < 0.46) {
        const sub = smoothstep(u / 0.46);
        return { pos: v3(Math.sin(sub * 1.3) * 3.2, 3.2, 14 + 5.8), look: v3(0, 2.6, 14), fov: 52 };
      }
      const sub = smoothstep((u - 0.46) / 0.54);
      return { pos: v3(lerp(2.2, 0.0, sub), lerp(3.4, 5.8, sub), lerp(1.5, -13.5, sub)), look: v3(lerp(0, -1.5, sub), lerp(3.2, -3.5, sub), lerp(-7.5, -34.0, sub)), fov: lerp(54, 62, sub) };
    }
    case 'cierre':
    default:
      return { pos: v3(0, 1.5, lerp(4.8, 6.2, s)), look: v3(0, 1.2, 0), fov: 52 };
  }
}

// ============================================================================
// UI & ESTADO DE REPRODUCCIÓN (MODO INTERACTIVO + MODO VIDEO + HEADLESS)
// ============================================================================
const els = {
  viewport: document.getElementById('viewport-9x16'),
  card: document.getElementById('editorial-card'),
  kicker: document.getElementById('card-kicker'),
  title: document.getElementById('card-title'),
  subtitle: document.getElementById('card-subtitle'),
  pills: document.getElementById('card-pills'),
  closing: document.getElementById('closing-screen'),
  closingRelease: document.getElementById('closing-release'),
  fade: document.getElementById('fade-curtain'),
  tabs: document.getElementById('scene-tabs'),
  drawer: document.getElementById('lore-drawer'),
  drawerTitle: document.getElementById('drawer-title'),
  drawerDesc: document.getElementById('drawer-desc'),
  drawerStats: document.getElementById('drawer-stats'),
  audio: document.getElementById('soundtrack'),
};
els.closingRelease.textContent = RELEASE_LABEL;

let appMode = 'interactive'; // 'interactive' | 'video' | 'headless'
let currentTime = 8.0; // Empieza en Plaza Colonial en Modo Interactivo
let activeSceneId = '';
let isPaused = false;
let orbitYaw = 0;
let orbitPitch = 0;
let orbitZoom = 1.0;

// Crear botones del selector de escenas
for (const sc of SCENES) {
  const b = document.createElement('button');
  b.className = 'scene-tab';
  b.textContent = sc.tab;
  b.dataset.scene = sc.id;
  b.addEventListener('click', () => {
    currentTime = sc.start + Math.min(2.2, (sc.end - sc.start) * 0.45);
    orbitYaw = 0;
    orbitPitch = 0;
    orbitZoom = 1.0;
    renderAt(currentTime);
  });
  els.tabs.appendChild(b);
}

function getSceneAt(t) {
  const ct = Math.max(0, Math.min(TOTAL_DURATION - 0.001, t));
  for (const sc of SCENES) {
    if (ct >= sc.start && ct < sc.end) return sc;
  }
  return SCENES[SCENES.length - 1];
}

function applySceneCard(sc) {
  if (activeSceneId === sc.id) return;
  activeSceneId = sc.id;
  for (const [id, grp] of Object.entries(threeScenes)) {
    grp.visible = id === sc.id;
  }
  rootScene.background = new THREE.Color(sc.bg);
  rootScene.fog = new THREE.FogExp2(sc.fogColor, sc.fogDensity);

  els.kicker.textContent = sc.kicker;
  els.title.textContent = sc.title;
  els.subtitle.textContent = sc.subtitle;
  els.pills.innerHTML = '';
  for (const p of sc.pills) {
    const sp = document.createElement('span');
    sp.className = 'pill';
    sp.textContent = p;
    els.pills.appendChild(sp);
  }
  els.drawerTitle.textContent = sc.title;
  els.drawerDesc.textContent = sc.lore;
  els.drawerStats.innerHTML = sc.stats.map((s) => `<li>${s}</li>`).join('');

  for (const btn of els.tabs.querySelectorAll('.scene-tab')) {
    btn.classList.toggle('active', btn.dataset.scene === sc.id);
  }
}

function renderAt(t) {
  const sc = getSceneAt(t);
  applySceneCard(sc);
  const dur = sc.end - sc.start;
  const localT = clamp01((t - sc.start) / dur);

  // Actualizar animaciones 3D de la escena activa
  for (const fn of animHooks) fn(t, sc.id);

  // Cámara cinematográfica + órbita manual en Modo Interactivo
  const camSpec = sampleSceneCamera(sc.id, appMode === 'interactive' ? 0.45 : localT);
  const offset = camSpec.pos.clone().sub(camSpec.look);
  if (appMode === 'interactive') {
    offset.multiplyScalar(orbitZoom);
    offset.applyAxisAngle(v3(0, 1, 0), orbitYaw);
    offset.y = Math.max(0.6, offset.y + orbitPitch * 4.5);
  }
  camera.position.copy(camSpec.look).add(offset);
  camera.fov = camSpec.fov;
  camera.updateProjectionMatrix();
  camera.lookAt(camSpec.look);

  // Transiciones suaves (cross-fade sutil en los bordes de escena)
  let curtain = 0;
  if (appMode !== 'interactive') {
    const edgeIn = clamp01((t - sc.start) / 0.42);
    const edgeOut = clamp01((sc.end - t) / 0.42);
    curtain = Math.max(1 - edgeIn, sc.id === 'cierre' ? 0 : 1 - edgeOut) * 0.88;
    if (sc.id === 'cierre') {
      const endFade = smoothstep((t - 57.4) / 1.5);
      curtain = Math.max(curtain, endFade);
    }
  }
  els.fade.style.opacity = curtain.toFixed(3);

  // Animación de tarjeta editorial (Escenas 1–7) vs Pantalla Final (Escena 8)
  if (sc.id === 'cierre') {
    els.card.style.opacity = '0';
    const cFade = appMode === 'interactive' ? 1 : smoothstep((t - 52.1) / 1.1);
    els.closing.style.opacity = cFade.toFixed(3);
  } else {
    els.closing.style.opacity = '0';
    let cardOp = 1;
    let cardY = 0;
    if (appMode !== 'interactive') {
      const cIn = smoothstep((t - sc.start - 0.35) / 0.65);
      const cOut = smoothstep((sc.end - t - 0.25) / 0.55);
      cardOp = Math.min(cIn, cOut);
      cardY = (1 - cIn) * 16;
    }
    els.card.style.opacity = cardOp.toFixed(3);
    els.card.style.transform = `translateY(${cardY.toFixed(1)}px)`;
  }

  renderer.render(rootScene, camera);
}

function handleResize() {
  const rect = els.viewport.getBoundingClientRect();
  const w = Math.max(1, Math.floor(rect.width));
  const h = Math.max(1, Math.floor(rect.height));
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
  renderAt(currentTime);
}
window.addEventListener('resize', handleResize);

// ============================================================================
// CONTROLES INTERACTIVOS (ORBITA MOUSE, ZOOM, MODO VIDEO, EXPORTACIÓN)
// ============================================================================
let dragging = false;
let lastX = 0;
let lastY = 0;
canvas.addEventListener('pointerdown', (e) => {
  if (appMode !== 'interactive') return;
  dragging = true;
  lastX = e.clientX;
  lastY = e.clientY;
});
window.addEventListener('pointermove', (e) => {
  if (!dragging || appMode !== 'interactive') return;
  orbitYaw -= (e.clientX - lastX) * 0.008;
  orbitPitch = Math.max(-0.6, Math.min(0.8, orbitPitch + (e.clientY - lastY) * 0.006));
  lastX = e.clientX;
  lastY = e.clientY;
});
window.addEventListener('pointerup', () => (dragging = false));
canvas.addEventListener('wheel', (e) => {
  if (appMode !== 'interactive') return;
  orbitZoom = Math.max(0.55, Math.min(1.65, orbitZoom + e.deltaY * 0.0008));
});

function enterVideoMode() {
  appMode = 'video';
  document.body.classList.remove('mode-interactive', 'ui-hidden');
  document.body.classList.add('mode-video');
  els.drawer.classList.remove('open');
  currentTime = 0;
  isPaused = false;
  els.audio.currentTime = 0;
  els.audio.play().catch(() => {});
}

function exitVideoMode() {
  appMode = 'interactive';
  document.body.classList.remove('mode-video');
  document.body.classList.add('mode-interactive');
  els.audio.pause();
  els.fade.style.opacity = '0';
}

document.getElementById('btn-play-video').addEventListener('click', enterVideoMode);
document.getElementById('btn-exit-video').addEventListener('click', exitVideoMode);
document.getElementById('btn-lore').addEventListener('click', () => els.drawer.classList.toggle('open'));
document.getElementById('btn-close-drawer').addEventListener('click', () => els.drawer.classList.remove('open'));
document.getElementById('btn-hide-ui').addEventListener('click', () => document.body.classList.toggle('ui-hidden'));

// Exportar video desde navegador (WebM/MP4 con MediaRecorder)
document.getElementById('btn-export-mp4').addEventListener('click', async () => {
  if (typeof MediaRecorder === 'undefined') {
    alert('Tu navegador no soporta MediaRecorder. Usa el archivo MP4 pre-renderizado en assets/trailer/CazadoresAndinos_Quito_9x16.mp4');
    return;
  }
  enterVideoMode();
  const stream = canvas.captureStream(60);
  const chunks = [];
  const mime = MediaRecorder.isTypeSupported('video/mp4') ? 'video/mp4' : 'video/webm;codecs=vp9';
  const rec = new MediaRecorder(stream, { mimeType: mime, videoBitsPerSecond: 8_000_000 });
  rec.ondataavailable = (ev) => ev.data.size && chunks.push(ev.data);
  rec.onstop = () => {
    const blob = new Blob(chunks, { type: mime });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = mime.includes('mp4') ? 'CazadoresAndinos_Quito_9x16.mp4' : 'CazadoresAndinos_Quito_9x16.webm';
    a.click();
    exitVideoMode();
  };
  rec.start();
  setTimeout(() => {
    if (rec.state !== 'inactive') rec.stop();
  }, TOTAL_DURATION * 1000 + 200);
});

window.addEventListener('keydown', (e) => {
  if (e.key === 'h' || e.key === 'H') document.body.classList.toggle('ui-hidden');
  if (e.key === 'Escape' && appMode === 'video') exitVideoMode();
  if (e.code === 'Space' && appMode !== 'headless') {
    e.preventDefault();
    isPaused = !isPaused;
    if (appMode === 'video') {
      if (isPaused) els.audio.pause();
      else els.audio.play().catch(() => {});
    }
  }
});

// ============================================================================
// HOOK DETERMINISTA PARA RENDERIZADO FRAME-A-FRAME 1080×1920 -> MP4
// ============================================================================
const params = new URLSearchParams(window.location.search);
if (params.get('headless') === '1') {
  appMode = 'headless';
  document.body.classList.remove('mode-interactive');
  document.body.classList.add('render-headless');
}

window.__TRAILER_READY = false;
window.__TRAILER_RENDER_AT = (tSec) => {
  appMode = 'headless';
  currentTime = tSec;
  renderAt(tSec);
};

// Loop en tiempo real (solo fuera de headless)
let prevPerf = performance.now();
function tick(now) {
  const dt = Math.min(0.05, (now - prevPerf) / 1000);
  prevPerf = now;
  if (appMode !== 'headless') {
    if (appMode === 'video' && !isPaused) {
      currentTime = !els.audio.paused && els.audio.currentTime > 0 ? els.audio.currentTime : currentTime + dt;
      if (currentTime >= TOTAL_DURATION) {
        exitVideoMode();
      }
    } else if (appMode === 'interactive' && !isPaused) {
      // Animación viva del escenario actual sin cambiar de escena
      renderAt(currentTime + Math.sin(now * 0.0001) * 0.0001);
      // Avanzar reloj de partículas suavemente dentro del rango de la escena
      const sc = getSceneAt(currentTime);
      for (const fn of animHooks) fn(now / 1000, sc.id);
      renderer.render(rootScene, camera);
      requestAnimationFrame(tick);
      return;
    }
    renderAt(currentTime);
    requestAnimationFrame(tick);
  }
}

handleResize();
window.__TRAILER_READY = true;
if (appMode !== 'headless') {
  requestAnimationFrame(tick);
}
