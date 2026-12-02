// Os tokens de cor da shell, e de onde cada um vem (0.524).
//
// Este arquivo substitui o core/palette.mjs provisorio. A 3.4c dizia, em
// letras, que os sete papeis dela valiam "ate o bloco de Appearance
// existir" — e esse bloco nunca tinha sido desenhado. O Theo fechou o
// desenho em 2026-12-01: o padrao de fabrica e o preset dele, que usa
// matugen, e o usuario personaliza CADA token como quiser.
//
// Sao 37 tokens numa lista unica. A face nomeia qualquer um deles, e nao
// sete papeis traduzidos para tokens depois: um token e um token, sem
// vocabulario duplo para documentar e sem camada no meio.
//
// COMO UM TOKEN VIRA COR
//
// O matugen produz, de uma imagem, todos os papeis M3 nos dois esquemas
// mais as paletas tonais. Quem roda o matugen e a CLI (`vtnc theme
// generate`), nunca a shell — a mesma divisao do banco da 0.517: so a CLI
// toca o mundo exterior. A shell le o JSON que ficou em disco.
//
// Para cada token, em cada modo, o usuario pode guardar um *spec*:
//
//   "light:<papel>" / "dark:<papel>"  um papel do matugen, de qualquer um
//                                     dos dois esquemas (segue a imagem)
//   "tone:<paleta>:<tom>"             um tom de paleta (segue a imagem)
//   "#rrggbb"                         cor fixa
//   "oled"                            preto puro no escuro, branco puro
//                                     no claro
//
// Sem spec, o token cai no papel M3 dele no modo atual. Um token com
// `follows` herda outro enquanto nao tem spec — a moldura da tela segue o
// fundo, para quem nunca mexer nela nao ter uma borda de cor errada.
//
// E, antes de o matugen ter rodado uma vez, cada token tem uma cor de
// reserva. Uma shell que nasce invisivel ate alguem gerar um tema nao e
// uma shell: e por isso que a reserva existe, e nao por elegancia.

const HEX = /^#[0-9a-fA-F]{6}$/;

export const TOKEN_GROUPS = ["Accent", "Surfaces", "Text", "Outline", "Status"];

// { token, role, group, title, follows?, fallback }
//
// `role` e o papel M3 que o token assume por padrao. `fallback` e a cor
// antes de o matugen existir — a paleta escura de reserva, a mesma ordem
// de grandeza do cinza que a shell usava ate aqui.
export const TOKENS = [
    { token: "primary", role: "primary", group: "Accent", title: "Primary", fallback: "#99ccfa" },
    { token: "overPrimary", role: "on_primary", group: "Accent", title: "On primary", fallback: "#003352" },
    { token: "primaryContainer", role: "primary_container", group: "Accent", title: "Primary container", fallback: "#094a72" },
    { token: "overPrimaryContainer", role: "on_primary_container", group: "Accent", title: "On primary container", fallback: "#cde5ff" },
    { token: "secondary", role: "secondary", group: "Accent", title: "Secondary", fallback: "#b8c8da" },
    { token: "overSecondary", role: "on_secondary", group: "Accent", title: "On secondary", fallback: "#233240" },
    { token: "secondaryContainer", role: "secondary_container", group: "Accent", title: "Secondary container", fallback: "#394857" },
    { token: "overSecondaryContainer", role: "on_secondary_container", group: "Accent", title: "On secondary container", fallback: "#d4e4f6" },
    { token: "tertiary", role: "tertiary", group: "Accent", title: "Tertiary", fallback: "#d2bfe7" },
    { token: "overTertiary", role: "on_tertiary", group: "Accent", title: "On tertiary", fallback: "#382a4a" },
    { token: "tertiaryContainer", role: "tertiary_container", group: "Accent", title: "Tertiary container", fallback: "#4f4061" },
    { token: "overTertiaryContainer", role: "on_tertiary_container", group: "Accent", title: "On tertiary container", fallback: "#eddcff" },
    { token: "inversePrimary", role: "inverse_primary", group: "Accent", title: "Inverse primary", fallback: "#2d628f" },

    { token: "background", role: "surface", group: "Surfaces", title: "Background", fallback: "#101418" },
    { token: "tintedBackground", role: "background", group: "Surfaces", title: "Tinted background", fallback: "#101418" },
    // A moldura e os cantos da tela (extra.1). Sem spec ela segue o
    // fundo: quem nunca abrir esta pagina nao fica com uma borda de cor
    // diferente do resto por acidente.
    { token: "frame", role: "surface", group: "Surfaces", title: "Frame", follows: "background", fallback: "#101418" },
    { token: "surface", role: "surface", group: "Surfaces", title: "Surface", fallback: "#101418" },
    { token: "surfaceDim", role: "surface_dim", group: "Surfaces", title: "Surface dim", fallback: "#101418" },
    { token: "surfaceBright", role: "surface_bright", group: "Surfaces", title: "Surface bright", fallback: "#36393e" },
    { token: "surfaceContainerLowest", role: "surface_container_lowest", group: "Surfaces", title: "Container lowest", fallback: "#0b0f12" },
    { token: "surfaceContainerLow", role: "surface_container_low", group: "Surfaces", title: "Container low", fallback: "#181c20" },
    { token: "surfaceContainer", role: "surface_container", group: "Surfaces", title: "Container", fallback: "#1c2024" },
    { token: "surfaceContainerHigh", role: "surface_container_high", group: "Surfaces", title: "Container high", fallback: "#272a2e" },
    { token: "surfaceContainerHighest", role: "surface_container_highest", group: "Surfaces", title: "Container highest", fallback: "#313539" },
    { token: "surfaceVariant", role: "surface_variant", group: "Surfaces", title: "Surface variant", fallback: "#42474e" },
    { token: "inverseSurface", role: "inverse_surface", group: "Surfaces", title: "Inverse surface", fallback: "#e0e2e8" },

    { token: "overBackground", role: "on_background", group: "Text", title: "On background", fallback: "#e0e2e8" },
    { token: "overSurface", role: "on_surface", group: "Text", title: "On surface", fallback: "#e0e2e8" },
    { token: "overSurfaceVariant", role: "on_surface_variant", group: "Text", title: "On surface variant", fallback: "#c2c7ce" },
    { token: "overInverseSurface", role: "inverse_on_surface", group: "Text", title: "On inverse surface", fallback: "#2d3135" },

    { token: "outline", role: "outline", group: "Outline", title: "Outline", fallback: "#8c9198" },
    { token: "outlineVariant", role: "outline_variant", group: "Outline", title: "Outline variant", fallback: "#42474e" },
    { token: "shadow", role: "shadow", group: "Outline", title: "Shadow", fallback: "#000000" },
    { token: "scrim", role: "scrim", group: "Outline", title: "Scrim", fallback: "#000000" },

    { token: "error", role: "error", group: "Status", title: "Error", fallback: "#ffb4ab" },
    { token: "overError", role: "on_error", group: "Status", title: "On error", fallback: "#690005" },
    { token: "errorContainer", role: "error_container", group: "Status", title: "Error container", fallback: "#93000a" },
    { token: "overErrorContainer", role: "on_error_container", group: "Status", title: "On error container", fallback: "#ffdad6" },

    // Aviso e sucesso (0.526). O M3 nao tem nenhum dos dois: `error` e o
    // unico papel de estado dele, e o matugen 4.2 nao produz mais nada
    // semantico — MEDIDO nos 50 papeis que ele devolve. O `base16` dele,
    // que por convencao teria laranja em base09 e verde em base0b, nao
    // preserva matiz: na imagem de teste o "vermelho" saiu roxo e o
    // "laranja" saiu azul.
    //
    // Entao eles entram como tokens proprios, que e o que a documentacao
    // do M3 PRESCREVE para estados que ela nao nomeia — nao e gambiarra
    // nossa. Mesmo caminho de `frame` e `tintedBackground`.
    //
    // O limite, dito em voz alta: diferente dos outros 38, estes nao
    // acompanham o papel de parede sozinhos. Derivar um ambar e um verde
    // da imagem exigiria gerar paleta tonal propria em HCT, que e
    // trabalho de outra ordem. Eles nascem na reserva e o usuario aponta
    // para onde quiser — hex, tom, papel — como qualquer outro token.
    //
    // O `role` deles e `error` so para a resolucao ter onde cair; o spec
    // padrao e substituido pela reserva na pratica, porque pintar um
    // aviso de vermelho-de-erro e pior do que o ambar fixo.
    { token: "warning", role: "error", group: "Status", title: "Warning", fallback: "#e0a458", noRole: true },
    { token: "overWarning", role: "on_error", group: "Status", title: "On warning", fallback: "#3d2a00", noRole: true },
    { token: "success", role: "error", group: "Status", title: "Success", fallback: "#7fc08f", noRole: true },
    { token: "overSuccess", role: "on_error", group: "Status", title: "On success", fallback: "#00391a", noRole: true },
];

export const TOKEN_NAMES = TOKENS.map((entry) => entry.token);

const BY_TOKEN = {};
for (const entry of TOKENS) BY_TOKEN[entry.token] = entry;

export function tokenMeta(token) {
    return BY_TOKEN[token] ?? null;
}

export function tokensInGroup(group) {
    return TOKENS.filter((entry) => entry.group === group);
}

export function isHexColor(value) {
    return HEX.test(String(value));
}

// Os papeis que o matugen entregou, para a tela de Appearance oferecer.
// Vem do arquivo, e nao de uma lista escrita aqui: o matugen pode ganhar
// papeis numa versao nova, e uma lista fixa esconderia os novos.
export function rolesIn(matugen) {
    return matugen && matugen.colors ? Object.keys(matugen.colors).sort() : [];
}

export function palettesIn(matugen) {
    return matugen && matugen.palettes ? Object.keys(matugen.palettes).sort() : [];
}

export function tonesIn(matugen, palette) {
    const entry = matugen && matugen.palettes ? matugen.palettes[palette] : null;
    return entry ? Object.keys(entry).sort((a, b) => Number(a) - Number(b)) : [];
}

// O spec padrao de um token num modo: o papel M3 dele naquele esquema.
export function defaultSpec(mode, token) {
    const meta = BY_TOKEN[token];
    // `noRole`: o token nao corresponde a papel M3 nenhum, entao ele nao
    // tem spec padrao e cai direto na reserva. Devolver `mode + ":error"`
    // aqui pintaria todo aviso de vermelho-de-erro, que e exatamente o
    // sinal que a cor existe para NAO dar.
    if (!meta || meta.noRole) return "";
    return `${mode}:${meta.role}`;
}

// A cor que um spec aponta, ou "" quando ele nao resolve.
//
// Devolver "" e nao lancar e deliberado: um spec pode apontar para um
// papel que o matugen daquela imagem nao produziu, e nesse caso o token
// cai no padrao e depois na reserva, em vez de a shell ficar sem cor.
export function specColor(matugen, mode, spec) {
    if (typeof spec !== "string" || spec === "") return "";
    if (spec === "oled") return mode === "light" ? "#ffffff" : "#000000";
    if (HEX.test(spec)) return spec.toLowerCase();

    const parts = spec.split(":");
    if (!matugen) return "";

    if ((parts[0] === "light" || parts[0] === "dark") && parts.length === 2) {
        const role = matugen.colors ? matugen.colors[parts[1]] : null;
        const value = role ? role[parts[0]] : null;
        return value && HEX.test(value.color ?? "") ? String(value.color).toLowerCase() : "";
    }

    if (parts[0] === "tone" && parts.length === 3) {
        const palette = matugen.palettes ? matugen.palettes[parts[1]] : null;
        const tone = palette ? palette[parts[2]] : null;
        return tone && HEX.test(tone.color ?? "") ? String(tone.color).toLowerCase() : "";
    }

    return "";
}

// A cor de um token, em tres degraus: o spec do usuario, o padrao do
// token, a reserva. `follows` entra antes de tudo, e so quando nao ha
// spec: um token que segue outro e indistinguivel dele ate alguem
// escolher.
//
// `seen` corta um ciclo se alguem um dia escrever follows circular. Sem
// ele isso seria uma pilha estourada no meio do desenho da shell, que e
// o pior lugar para descobrir um erro de tabela.
export function resolveToken(matugen, colors, mode, token, seen) {
    const meta = BY_TOKEN[token];
    if (!meta) return "#ff00ff";

    const spec = ((colors ?? {})[mode] ?? {})[token] ?? "";

    if (spec === "" && meta.follows) {
        const visited = seen ?? [];
        if (visited.indexOf(token) === -1)
            return resolveToken(matugen, colors, mode, meta.follows, visited.concat([token]));
    }

    return specColor(matugen, mode, spec)
        || specColor(matugen, mode, defaultSpec(mode, token))
        || meta.fallback;
}

// Todos os tokens de um modo, de uma vez. E o que a shell liga nas suas
// propriedades, e o que a CLI imprime.
export function resolveAll(matugen, colors, mode) {
    const out = {};
    for (const entry of TOKENS)
        out[entry.token] = resolveToken(matugen, colors, mode, entry.token);
    return out;
}

// Um spec em palavras, para a tela de Appearance mostrar o que esta
// escolhido sem o usuario ler "dark:on_surface_variant".
export function describeSpec(spec) {
    if (typeof spec !== "string" || spec === "") return "Auto";
    if (spec === "oled") return "Pure black / white";
    if (HEX.test(spec)) return spec.toLowerCase();

    const parts = spec.split(":");
    const pretty = (text) => text.split("_")
        .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
        .join(" ");

    if (parts.length === 2 && (parts[0] === "light" || parts[0] === "dark"))
        return `${parts[0] === "light" ? "Light" : "Dark"} · ${pretty(parts[1])}`;
    if (parts[0] === "tone" && parts.length === 3)
        return `${pretty(parts[1])} · tone ${parts[2]}`;
    return spec;
}

// O que `vtnc theme <token> set <modo> <spec>` aceita. Um spec que nao
// resolve HOJE nao e recusado — ele pode apontar para um papel que a
// proxima imagem vai trazer, e recusar isso impediria configurar o tema
// antes de gerar. O que se recusa e a FORMA errada, que nunca vai
// resolver.
export function specProblem(spec) {
    if (typeof spec !== "string") return "a spec must be text";
    if (spec === "" || spec === "oled") return null;
    if (spec.startsWith("#"))
        return HEX.test(spec) ? null : `"${spec}" is not a #rrggbb colour`;

    const parts = spec.split(":");
    if ((parts[0] === "light" || parts[0] === "dark") && parts.length === 2)
        return parts[1] ? null : "light:/dark: needs a role name after it";
    if (parts[0] === "tone") {
        if (parts.length !== 3) return 'a tone is written "tone:<palette>:<tone>"';
        if (!parts[1]) return "the palette name is missing";
        if (!/^\d+$/.test(parts[2])) return `"${parts[2]}" is not a tone number`;
        return null;
    }
    return `"${spec}" is not a spec: use "", oled, #rrggbb, light:<role>, dark:<role> or tone:<palette>:<tone>`;
}
