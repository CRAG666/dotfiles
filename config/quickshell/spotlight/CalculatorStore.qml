import Quickshell
import Quickshell.Io
import QtQuick

// Inline math ("sqrt(16)*2") answered at once; anything else with a digit or a
// clock ("5 km to mi", "100 usd to mxn", "20% of 350", "0xff", "5pm cdmx in
// tokyo", "days until dec 25", "in 3 weeks") goes, debounced, to the helper
// calc (qalc, date and zoneinfo). Enter copies the result.
Scope {
    id: root
    property string query: ""   // sent to the helper, debounced; "" clears the answer
    property var answer: null   // { query, value, detail }


    readonly property var names: ({ sqrt: "Math.sqrt", sin: "Math.sin", cos: "Math.cos", tan: "Math.tan", log: "Math.log10", ln: "Math.log", abs: "Math.abs", round: "Math.round", floor: "Math.floor", ceil: "Math.ceil", pi: "Math.PI", e: "Math.E" })
    // the last text calculated and its value: a keystroke calculates twice
    // (items and the lookup's command), and each compiled a Function. Fields of
    // a plain object, not properties, so a binding that calculates (the
    // selection's type) does not depend on them
    readonly property var last: ({ text: null, value: null })

    function calculate(text) {
        if (text !== last.text) {
            last.value = evaluate(text);
            last.text = text;
        }
        return last.value;
    }

    // arithmetic only: the input is whitelisted to numbers, operators and the
    // Math names above before it is evaluated
    function evaluate(text) {
        const expression = text.replace(/^=/, "").trim();
        const words = expression.match(/[a-z]+/gi) ?? [];
        if (!/\d/.test(expression) || !/^[\d\sa-z.+\-*/%^()]+$/i.test(expression) || !/[+\-*/%^(]/.test(expression))
            return null;
        if (words.some(word => !(word.toLowerCase() in names)))
            return null;
        const source = expression.replace(/[a-z]+/gi, word => names[word.toLowerCase()]).replace(/\^/g, "**");
        let value;
        try {
            value = Function(`"use strict"; return (${source});`)();
        } catch (error) {
            if (error instanceof SyntaxError)
                return null;
            throw error;
        }
        return typeof value === "number" && isFinite(value) ? String(Number(value.toPrecision(12))) : null;
    }

    function items(text) {
        const value = calculate(text);
        if (value !== null)
            return [{ key: "calc", kind: "calc", store: root, title: value, icon: "accessories-calculator", value, expression: text, detail: text + " =" }];
        if (answer?.query === text)
            return [{ key: "calc", kind: "calc", store: root, title: answer.value, icon: "accessories-calculator", value: answer.value, expression: text, detail: answer.detail }];
        return [];
    }

    function describe(item) {
        return { glyph: item.value, title: item.detail, actions: [["Enter", "Copy result"]] };
    }

    function activate(item, keys) {
        Spot.copy(item.value);
        return true;
    }

    Lookup {
        query: root.query
        // at every keystroke: the resident helper answers zones and dates at once,
        // qalc's conversions in ~40 ms, and an answer to an old query is dropped
        interval: 0
        helper: true
        command: query => !/\d|^(now|time)\b/i.test(query) || root.calculate(query) !== null ? null : ["calc", query]
        onDone: output => {
            const answer = output.trim() ? JSON.parse(output) : null;
            root.answer = answer ? Object.assign({ query: root.query }, answer) : null;
        }
    }
}
