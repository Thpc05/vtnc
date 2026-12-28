.pragma library
// Regras dos tipos de opção: o que é um valor válido e o que o texto quer dizer.

function isObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

// O valor de "a.b" dentro de um objeto: undefined se falta, null se o caminho
// passa por algo que não é objeto (a shell também não o lê).
function read(object, key) {
    for (const part of key.split(".")) {
        if (object === undefined)
            return undefined;
        if (!isObject(object))
            return null;
        object = Object.prototype.hasOwnProperty.call(object, part) ? object[part] : undefined;
    }
    return object;
}

function isColor(text) {
    if (typeof text !== "string" || text === "")
        return false;
    if (text.charAt(0) === "#")
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8}|[0-9a-fA-F]{9}|[0-9a-fA-F]{12})$/.test(text);
    try { // nomes como "red": o Qt recusa os que não conhece
        return Qt.colorEqual(text, text);
    } catch (error) {
        return false;
    }
}

function inRange(value, min, max) {
    return (min === undefined || value >= min) && (max === undefined || value <= max);
}

// Se a shell aceita e usa este valor do arquivo. "min" e "max" são os limites
// que ela mesma impõe.
function valid(option, value) {
    switch (option.type) {
    case "boolean":
        return typeof value === "boolean";
    case "number":
        return typeof value === "number" && isFinite(value) && inRange(value, option.min, option.max);
    case "color": // vazio: a shell usa o padrão
        return value === "" || value === null || isColor(value);
    case "text":
        return typeof value === "string" || value === null;
    case "command":
        return (typeof value === "string" && value !== "")
            || (Array.isArray(value) && value.length > 0 && value.every(part => typeof part === "string"));
    case "choice":
        return option.choices.some(choice => choice.value === value);
    case "monitor":
        return typeof value === "string";
    }
    return false;
}

// Do texto digitado para o valor; undefined se está pela metade, errado ou fora
// do que a janela aceita ("typeMin" e "typeMax", para um erro de digitação não
// estragar a tela).
function parse(option, text) {
    let value = text;
    if (option.type === "number") {
        const pattern = option.integer ? /^-?\d+$/ : /^-?\d+([.,]\d+)?$/;
        if (!pattern.test(text.trim()))
            return undefined;
        value = Number(text.trim().replace(",", "."));
        if (!inRange(value, option.typeMin, option.typeMax))
            return undefined;
    } else if (text === "") {
        return undefined;
    } else if (option.type === "command" && text.charAt(0) === "[") {
        try {
            value = JSON.parse(text);
        } catch (error) {
            return undefined;
        }
        if (!Array.isArray(value))
            return undefined;
    }
    return valid(option, value) ? value : undefined;
}

function format(value) {
    if (value === undefined || value === null)
        return "";
    return typeof value === "object" ? JSON.stringify(value) : String(value);
}
