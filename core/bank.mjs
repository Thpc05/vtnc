// O banco de extensões (0.517): a lista de plugins que o Theo aprovou.
//
// Este arquivo é só forma — validar o índice, achar uma entrada, montar os
// argumentos de git. Nada aqui abre socket nem toca disco, para o banco
// inteiro ser testável sem internet e sem servidor (é o motivo de a 4.9
// ter separado este passo de todos os outros).
//
// POR QUE O BANCO CONTÉM O CÓDIGO, E NÃO APONTA PARA ELE
//
// O Theo aprova cada plugin e decidiu não fixar versão. As duas coisas só
// convivem se o banco contiver o código: aprovar é o próprio merge, e o
// que ele mesclou é literalmente o que o usuário baixa. Se o banco apenas
// apontasse para o repositório de cada autor, sem fixar commit, a
// aprovação seria de um alvo móvel — revisado hoje, trocado amanhã, e o
// usuário baixando o que ninguém viu.
//
// É por isso que `created` e `updated` no índice dizem a verdade: eles
// falam do que está NO BANCO.

export const BANK_DEFAULT_URL = "https://github.com/Thpc05/vtnc-plugins.git";
export const BANK_INDEX_FILE = "index.json";

// Um id de entrada é o mesmo id de plugin de sempre (4.11): um segmento,
// minúsculo. A pasta dentro do banco é derivada dele e nunca lida do
// índice — um índice que pudesse escolher a pasta poderia escolher
// `../../algo`.
const SEGMENT = /^[a-z][a-z0-9-]*$/;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

// A forma nao basta: "2026-13-01" casa com a expressao acima e nao e uma
// data. Como `created` e `updated` sao o que o Theo pos no lugar de fixar
// versao, eles sao a unica coisa que o usuario tem para saber o que esta
// baixando - uma data impossivel ali nao serve nem para ordenar.
function isRealDate(text) {
    if (!ISO_DATE.test(text ?? "")) return false;
    const date = new Date(text + "T00:00:00Z");
    return !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === text;
}

export function pluginPathInBank(id) {
    return "plugins/" + id;
}

export function validateBankEntry(entry) {
    const errors = [];
    if (!entry || typeof entry !== "object" || Array.isArray(entry))
        return ["cada entrada do banco precisa ser um objeto JSON"];

    if (!SEGMENT.test(entry.id ?? ""))
        errors.push(`id "${entry.id}" precisa ser um segmento minusculo`);
    for (const field of ["title", "author", "summary"])
        if (typeof entry[field] !== "string" || entry[field].length === 0)
            errors.push(`${field} precisa estar preenchido`);

    // `created` e `updated` sao o que o Theo escolheu no lugar de fixar
    // versao: eles dizem quando aquilo entrou no banco e quando mudou
    // dentro dele.
    for (const field of ["created", "updated"])
        if (!isRealDate(entry[field]))
            errors.push(`${field} precisa ser uma data AAAA-MM-DD de verdade`);

    // As capacidades da 4.5 vem do indice para a tela PODER mostra-las
    // antes de baixar. Elas sao declaracao do autor, nao medida da shell:
    // a 4.6 e explicita em que a confianca vem da revisao.
    if (entry.capabilities !== undefined) {
        if (!Array.isArray(entry.capabilities)) errors.push("capabilities precisa ser uma lista");
        else for (const capability of entry.capabilities)
            if (typeof capability !== "string" || capability.length === 0)
                errors.push("cada capability precisa ser um texto");
    }

    // O preview e um caminho DENTRO do banco, pelo mesmo motivo da pasta.
    if (entry.preview !== undefined) {
        if (typeof entry.preview !== "string" || entry.preview.length === 0)
            errors.push("preview precisa ser um caminho");
        else if (entry.preview.startsWith("/") || entry.preview.split("/").includes(".."))
            errors.push("preview precisa ser um caminho relativo, sem subir de pasta");
    }

    return errors;
}

// O indice inteiro. Uma entrada ruim e descartada com o motivo escrito, e
// nao derruba as outras - mesma regra da 3.4d, pelo mesmo motivo: um
// registro mal escrito nao pode esconder o banco todo.
export function readIndex(raw) {
    let parsed;
    try {
        parsed = JSON.parse(raw);
    } catch (error) {
        return { entries: [], problems: ["o indice do banco nao e JSON valido: " + error.message] };
    }
    if (!parsed || !Array.isArray(parsed.plugins))
        return { entries: [], problems: ["o indice precisa ser { plugins: [...] }"] };

    const entries = [];
    const problems = [];
    const seen = new Set();
    for (const entry of parsed.plugins) {
        const errors = validateBankEntry(entry);
        if (errors.length > 0) {
            problems.push(`${entry?.id ?? "(sem id)"}: ${errors.join("; ")}`);
            continue;
        }
        if (seen.has(entry.id)) {
            problems.push(`${entry.id}: aparece duas vezes no indice`);
            continue;
        }
        seen.add(entry.id);
        entries.push({
            id: entry.id,
            title: entry.title,
            author: entry.author,
            summary: entry.summary,
            created: entry.created,
            updated: entry.updated,
            capabilities: entry.capabilities ?? [],
            preview: entry.preview ?? "",
            path: pluginPathInBank(entry.id),
        });
    }
    return { entries, problems };
}

export function bankEntry(index, id) {
    return index.entries.find((entry) => entry.id === id) ?? null;
}

// Os argumentos de git, montados aqui para poderem ser LIDOS num teste
// sem nada ser executado. Um clone raso e esparso traz uma pasta so: o
// banco cresce com o tempo e ninguem precisa da colecao inteira para
// instalar um plugin.
export function cloneArgs(url, destination) {
    return ["clone", "--depth", "1", "--filter=blob:none", "--sparse", url, destination];
}

// O que o checkout esparso traz. Sempre o indice e a pasta de previews -
// sao pequenos e sao o que a pagina Plugins precisa para desenhar o banco
// INTEIRO sem baixar plugin nenhum. As pastas de plugin entram uma a uma,
// conforme o usuario instala.
export const BANK_PREVIEW_DIR = "previews";

export function sparsePatterns(installedIds) {
    return [BANK_INDEX_FILE, BANK_PREVIEW_DIR, ...installedIds.map(pluginPathInBank)];
}

export function sparseArgs(installedIds) {
    return ["sparse-checkout", "set", "--no-cone", ...sparsePatterns(installedIds)];
}

// Atualizar e BUSCAR e RESETAR, e nao `pull`. Dois motivos, os dois
// medidos: num clone raso o `pull --ff-only` recusa com "Not possible to
// fast-forward" assim que o banco ganha um commit novo, porque o historico
// local nao alcanca o remoto; e a copia local e cache, nunca editada por
// ninguem, entao nao ha nada para preservar numa fusao.
export function fetchArgs() {
    return ["fetch", "--depth", "1", "origin"];
}

export function resetArgs() {
    return ["reset", "--hard", "FETCH_HEAD"];
}
