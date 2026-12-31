.pragma library
// Rules of the option types: what a valid value is and what the text means.

function isObject(value) {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

// The value of "a.b" inside an object: undefined if missing, null if the path
// goes through something that isn't an object (the shell doesn't read it either).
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
    try { // names like "red": Qt rejects the ones it doesn't know
        return Qt.colorEqual(text, text);
    } catch (error) {
        return false;
    }
}

function inRange(value, min, max) {
    return (min === undefined || value >= min) && (max === undefined || value <= max);
}

// Whether the shell accepts and uses this value from the file. "min" and "max"
// are the limits it enforces itself.
function valid(option, value) {
    switch (option.type) {
    case "boolean":
        return typeof value === "boolean";
    case "number":
        return typeof value === "number" && isFinite(value) && inRange(value, option.min, option.max);
    case "color": // empty: the shell uses the default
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

// What a person can type in a number option, in words: "0 to 200, no decimals",
// "a number, at least 1" or "a whole number".
function limits(option) {
    const low = option.typeMin ?? option.min;
    const high = option.typeMax ?? option.max;
    if (low !== undefined && high !== undefined)
        return low + " to " + high + (option.integer ? ", no decimals" : "");
    return (option.integer ? "a whole number" : "a number")
        + (low !== undefined ? ", at least " + low : high !== undefined ? ", at most " + high : "");
}

// Takes "a.b" out of an object, with the objects that are left empty; something
// else in the way goes too. Returns whether there was anything to take.
function remove(object, key) {
    const dot = key.indexOf(".");
    const part = dot < 0 ? key : key.slice(0, dot);
    if (!Object.prototype.hasOwnProperty.call(object, part))
        return false;
    const child = object[part];
    if (dot >= 0 && isObject(child)) {
        if (!remove(child, key.slice(dot + 1)))
            return false;
        if (Object.keys(child).length > 0)
            return true;
    }
    delete object[part];
    return true;
}

// The limits for a change that starts at the number "base": what can be typed,
// widened to a value already beyond it, never past what the shell accepts.
function bounds(option, base) {
    return {
        min: Math.max(option.min ?? -Infinity, Math.min(option.typeMin ?? option.min ?? -Infinity, base)),
        max: Math.min(option.max ?? Infinity, Math.max(option.typeMax ?? option.max ?? Infinity, base))
    };
}

// From typed text to value; undefined if it is half done, wrong or outside what
// the window accepts ("typeMin" and "typeMax", so a typo doesn't wreck the
// screen). With "base", the value in use, the limits are those of "bounds".
function parse(option, text, base) {
    let value = text;
    if (option.type === "number") {
        const pattern = option.integer ? /^-?\d+$/ : /^-?\d+([.,]\d+)?$/;
        const typed = text.trim();
        // As "format" writes a very small or very large number: "1e-7".
        if (!pattern.test(typed) && String(Number(typed)) !== typed)
            return undefined;
        value = Number(typed.replace(",", "."));
        const limit = typeof base === "number" ? bounds(option, base) : { min: option.typeMin, max: option.typeMax };
        if (!inRange(value, limit.min, limit.max) || (option.integer && !Number.isInteger(value)))
            return undefined;
    } else if (text === "" && !option.optional) { // "optional": can be cleared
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
