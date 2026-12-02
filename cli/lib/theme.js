// Rodar o matugen (0.524). O segundo e ultimo lugar da CLI que fala com
// o mundo exterior — o primeiro e o banco da 0.517 — e, como la, a shell
// nao participa: ela le o arquivo que isto deixou em disco.
//
// Por que a CLI e nao a shell: a invariante da 4.17, levada adiante. Um
// processo externo aberto pela shell roda antes de a tela aparecer e
// falha onde ninguem ve. Aqui ele roda quando alguem pede, e o erro sai
// no terminal de quem pediu.
import { execFileSync } from "node:child_process";
import { writeFileSync, mkdirSync, existsSync, readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { matugenFile } from "./paths.js";

export class ThemeError extends Error {}

// A saida de `--dry-run -j hex` traz os DOIS modos e as paletas tonais
// de uma vez, que e exatamente o que a resolucao de tokens precisa.
// Gerar so o modo atual obrigaria a rodar de novo ao trocar de modo, e o
// usuario veria a shell piscar sem cor no meio.
//
// Duas coisas MEDIDAS contra o matugen 4.2.0, e nao supostas:
//
// 1. Os sinalizadores sao GLOBAIS e vem antes do subcomando. Depois de
//    `image` eles sao recusados.
// 2. Sem `--prefer`, quando a imagem tem mais de uma cor candidata, o
//    matugen quer escolha do usuario e RECUSA se nao detectar terminal:
//    "Multiple source colors found, no preference was inputted, and a
//    terminal was not detected." Como quem chama isto quase sempre e um
//    botao da tela, sem terminal nenhum, a preferencia e obrigatoria
//    aqui — sem ela o caso comum falharia e o caso de teste passaria.
//
// "saturation" e a escolha: de um papel de parede, a cor que vira acento
// deve ser a mais viva, nao a mais escura ou a mais clara.
export const DEFAULT_SCHEME = "scheme-tonal-spot";
export const SOURCE_PREFERENCE = "saturation";

export function generateArgs(imagePath, scheme) {
    return [
        "--dry-run", "--json", "hex", "--prefer", SOURCE_PREFERENCE,
        "image", imagePath, "--type", scheme,
    ];
}

export function generate(imagePath, scheme = DEFAULT_SCHEME) {
    const image = resolve(imagePath);
    if (!existsSync(image))
        throw new ThemeError(`no such image: ${imagePath}`);

    let raw;
    try {
        raw = execFileSync("matugen", generateArgs(image, scheme), {
            encoding: "utf8",
            stdio: ["ignore", "pipe", "pipe"],
        });
    } catch (error) {
        if (error.code === "ENOENT")
            throw new ThemeError("matugen is not installed, or not on PATH");
        const stderr = String(error.stderr ?? "").trim().split("\n").filter(Boolean);
        throw new ThemeError(stderr.length ? stderr[stderr.length - 1] : `matugen failed: ${error.message}`);
    }

    let parsed;
    try {
        parsed = JSON.parse(raw);
    } catch (error) {
        throw new ThemeError("matugen did not return JSON — is the version supported?");
    }
    if (!parsed || !parsed.colors)
        throw new ThemeError("matugen returned JSON without a `colors` object");

    const target = matugenFile();
    mkdirSync(dirname(target), { recursive: true });
    // O arquivo e trocado inteiro, e nao mesclado: ele e a saida de UMA
    // imagem, e misturar duas daria um tema que nenhuma delas produz.
    writeFileSync(target, JSON.stringify(parsed, null, 2) + "\n");
    return { file: target, source: image, scheme: scheme, parsed: parsed };
}

export function readMatugen() {
    const file = matugenFile();
    if (!existsSync(file)) return null;
    try {
        return JSON.parse(readFileSync(file, "utf8"));
    } catch (error) {
        // Um arquivo quebrado nao derruba a CLI: os tokens caem na
        // reserva, que e exatamente o estado "antes de gerar".
        return null;
    }
}
