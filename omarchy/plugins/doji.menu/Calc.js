.pragma library

// Safe, zero-dependency recursive-descent math evaluator for quick launcher
// inline calculations. Supports arithmetic, percentages ("15% of 240",
// "200 + 15%"), implicit multiplication ("2(3+4)", "2pi"), common math
// functions, and constants. Returns { expression, value, rawValue } or null.

var CONSTANTS = {
  pi: Math.PI,
  e: Math.E,
  tau: Math.PI * 2
};

var FUNCTIONS = {
  sqrt: function(x) { return Math.sqrt(x); },
  cbrt: function(x) { return typeof Math.cbrt === "function" ? Math.cbrt(x) : (x < 0 ? -Math.pow(-x, 1 / 3) : Math.pow(x, 1 / 3)); },
  abs: function(x) { return Math.abs(x); },
  round: function(x) { return Math.round(x); },
  floor: function(x) { return Math.floor(x); },
  ceil: function(x) { return Math.ceil(x); },
  sin: function(x) { return Math.sin(x); },
  cos: function(x) { return Math.cos(x); },
  tan: function(x) { return Math.tan(x); },
  asin: function(x) { return Math.asin(x); },
  acos: function(x) { return Math.acos(x); },
  atan: function(x) { return Math.atan(x); },
  log: function(x) { return Math.log(x) / Math.LN10; },
  ln: function(x) { return Math.log(x); },
  log2: function(x) { return Math.log(x) / Math.LN2; },
  exp: function(x) { return Math.exp(x); },
  pow: function(a, b) { return Math.pow(a, b); },
  min: function() { return Math.min.apply(null, arguments); },
  max: function() { return Math.max.apply(null, arguments); }
};

function cleanNumberString(num) {
  if (!isFinite(num) || isNaN(num)) return null;
  if (Object.is && Object.is(num, -0)) num = 0;
  if (num === 0) return "0";

  // Eliminate IEEE-754 noise like 0.1 + 0.2 = 0.30000000000000004
  var rounded = Number(num.toPrecision(12));
  if (Math.abs(rounded) >= 1e15 || (Math.abs(rounded) > 0 && Math.abs(rounded) < 1e-9)) {
    return rounded.toExponential(6).replace(/\.?0+e/, "e");
  }
  return String(rounded);
}

function formatDisplayNumber(rawStr) {
  if (!rawStr || rawStr.indexOf("e") >= 0 || rawStr.indexOf("E") >= 0) return rawStr;
  var parts = rawStr.split(".");
  var intPart = parts[0];
  var neg = intPart.charAt(0) === "-";
  if (neg) intPart = intPart.slice(1);
  var grouped = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  return (neg ? "-" : "") + grouped + (parts.length > 1 ? "." + parts[1] : "");
}

function tokenize(src) {
  var tokens = [];
  var i = 0;
  var len = src.length;

  while (i < len) {
    var ch = src.charAt(i);
    if (ch === " " || ch === "\t" || ch === "\n") {
      i++;
      continue;
    }

    // Numbers (allow internal thousands commas like 1,200.50)
    if ((ch >= "0" && ch <= "9") || (ch === "." && i + 1 < len && src.charAt(i + 1) >= "0" && src.charAt(i + 1) <= "9")) {
      var start = i;
      var hasDot = false;
      while (i < len) {
        var c = src.charAt(i);
        if (c >= "0" && c <= "9") {
          i++;
        } else if (c === "." && !hasDot) {
          hasDot = true;
          i++;
        } else if (c === "," && !hasDot && i + 3 < len
            && src.charAt(i + 1) >= "0" && src.charAt(i + 1) <= "9"
            && src.charAt(i + 2) >= "0" && src.charAt(i + 2) <= "9"
            && src.charAt(i + 3) >= "0" && src.charAt(i + 3) <= "9") {
          i++;
        } else {
          break;
        }
      }
      var numText = src.slice(start, i).replace(/,/g, "");
      var val = parseFloat(numText);
      if (isNaN(val)) return null;
      tokens.push({ type: "num", value: val });
      continue;
    }

    // Identifiers (functions, constants, "of")
    if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")) {
      var idStart = i;
      while (i < len) {
        var ic = src.charAt(i);
        if ((ic >= "a" && ic <= "z") || (ic >= "A" && ic <= "Z") || (ic >= "0" && ic <= "9")) i++;
        else break;
      }
      var ident = src.slice(idStart, i).toLowerCase();
      tokens.push({ type: "id", value: ident });
      continue;
    }

    if (ch === "*" && i + 1 < len && src.charAt(i + 1) === "*") {
      tokens.push({ type: "op", value: "^" });
      i += 2;
      continue;
    }

    if (ch === "+" || ch === "-" || ch === "*" || ch === "/" || ch === "%" || ch === "^") {
      tokens.push({ type: "op", value: ch });
      i++;
      continue;
    }

    if (ch === "(" || ch === ")" || ch === ",") {
      tokens.push({ type: ch, value: ch });
      i++;
      continue;
    }

    return null;
  }

  return tokens;
}

function insertImplicitMultiplication(tokens) {
  var out = [];
  for (var i = 0; i < tokens.length; i++) {
    var prev = out.length > 0 ? out[out.length - 1] : null;
    var cur = tokens[i];
    if (prev) {
      var prevEndsValue = prev.type === "num" || prev.type === ")" || (prev.type === "id" && CONSTANTS.hasOwnProperty(prev.value)) || (prev.type === "op" && prev.value === "%" && (cur.type === "(" || cur.type === "id"));
      var curStartsValue = cur.type === "(" || cur.type === "id" || cur.type === "num";
      var prevIsFuncName = prev.type === "id" && FUNCTIONS.hasOwnProperty(prev.value) && cur.type === "(";
      var curIsOfKeyword = cur.type === "id" && cur.value === "of";
      var prevIsOfKeyword = prev.type === "id" && prev.value === "of";
      if (prevEndsValue && curStartsValue && !prevIsFuncName && !curIsOfKeyword && !prevIsOfKeyword) {
        // Avoid turning "100% 50" into anything weird unless it's "(...)" or "pi"
        if (!(prev.type === "op" && prev.value === "%" && cur.type === "num")) {
          out.push({ type: "op", value: "*" });
        }
      }
    }
    out.push(cur);
  }
  return out;
}

function isLikelyMathQuery(raw, tokens) {
  if (!tokens || tokens.length === 0) return false;
  if (raw.charAt(0) === "=") return true;

  var hasOperator = false;
  var hasFunction = false;
  var hasNumber = false;
  for (var i = 0; i < tokens.length; i++) {
    var t = tokens[i];
    if (t.type === "num") hasNumber = true;
    else if (t.type === "op") hasOperator = true;
    else if (t.type === "id") {
      if (FUNCTIONS.hasOwnProperty(t.value)) hasFunction = true;
      else if (t.value === "of") hasOperator = true;
    }
  }

  // Require either a function call (e.g. sqrt(16)) or a number + operator (e.g. 2+2, 50%)
  // so plain app searches like "e", "1password", or "2026" don't trigger calculator mode.
  return hasFunction || (hasNumber && hasOperator);
}

function evaluate(rawInput) {
  var raw = String(rawInput || "").trim();
  if (!raw) return null;

  var expr = raw;
  if (expr.charAt(0) === "=") expr = expr.slice(1).trim();
  if (!expr) return null;

  // Normalize common Unicode math symbols
  var normalized = expr
    .replace(/×/g, "*")
    .replace(/÷/g, "/")
    .replace(/[−–—]/g, "-");

  var rawTokens = tokenize(normalized);
  if (!rawTokens || !isLikelyMathQuery(raw, rawTokens)) return null;

  var tokens = insertImplicitMultiplication(rawTokens);
  var pos = 0;

  function peek() { return pos < tokens.length ? tokens[pos] : null; }
  function consume() { return tokens[pos++]; }

  function parseExpression() {
    var left = parseTerm();
    if (left === null) return null;

    while (true) {
      var t = peek();
      if (!t || t.type !== "op" || (t.value !== "+" && t.value !== "-")) break;
      consume();
      var rightInfo = parseTermWithPercent();
      if (rightInfo === null) return null;
      if (rightInfo.isPercent) {
        // Percentage offset behavior: 200 + 15% = 230, 200 - 15% = 170
        left = t.value === "+" ? left + left * rightInfo.value : left - left * rightInfo.value;
      } else {
        left = t.value === "+" ? left + rightInfo.value : left - rightInfo.value;
      }
    }
    return left;
  }

  function parseTermWithPercent() {
    var startPos = pos;
    var val = parseTerm();
    if (val === null) return null;
    // Check if the term was a simple "<expr>%" without further * or / after %
    var wasPercent = pos > startPos && tokens[pos - 1].type === "op" && tokens[pos - 1].value === "%";
    return { value: val, isPercent: wasPercent };
  }

  function parseTerm() {
    var left = parsePower();
    if (left === null) return null;

    while (true) {
      var t = peek();
      if (!t) break;
      if (t.type === "id" && t.value === "of") {
        consume();
        var target = parseTerm();
        if (target === null) return null;
        left = left * target;
        continue;
      }
      if (t.type !== "op" || (t.value !== "*" && t.value !== "/" && t.value !== "%")) break;
      // If '%' is not followed by a primary value, it's a postfix percent operator (handled in parsePostfix)
      if (t.value === "%") break;
      consume();
      var right = parsePower();
      if (right === null) return null;
      if (t.value === "*") left = left * right;
      else {
        if (right === 0) return null;
        left = left / right;
      }
    }
    return left;
  }

  function parsePower() {
    var base = parseUnary();
    if (base === null) return null;
    var t = peek();
    if (t && t.type === "op" && t.value === "^") {
      consume();
      var exp = parsePower();
      if (exp === null) return null;
      return Math.pow(base, exp);
    }
    return base;
  }

  function parseUnary() {
    var t = peek();
    if (t && t.type === "op" && (t.value === "+" || t.value === "-")) {
      consume();
      var val = parseUnary();
      if (val === null) return null;
      return t.value === "-" ? -val : val;
    }
    return parsePostfix();
  }

  function parsePostfix() {
    var val = parsePrimary();
    if (val === null) return null;
    while (true) {
      var t = peek();
      if (t && t.type === "op" && t.value === "%") {
        // Distinguish postfix percent (e.g. "15% of 200", "50%", "200 + 15%")
        // vs binary modulo (e.g. "10 % 3")
        var next = pos + 1 < tokens.length ? tokens[pos + 1] : null;
        var nextStartsFactor = next && (next.type === "num" || next.type === "(" || (next.type === "id" && next.value !== "of"));
        if (nextStartsFactor) {
          consume();
          var modRight = parsePower();
          if (modRight === null || modRight === 0) return null;
          val = val % modRight;
        } else {
          consume();
          val = val / 100;
        }
      } else {
        break;
      }
    }
    return val;
  }

  function parsePrimary() {
    var t = peek();
    if (!t) return null;

    if (t.type === "num") {
      consume();
      return t.value;
    }

    if (t.type === "(") {
      consume();
      var inner = parseExpression();
      if (inner === null) return null;
      var close = peek();
      if (!close || close.type !== ")") return null;
      consume();
      return inner;
    }

    if (t.type === "id") {
      consume();
      if (CONSTANTS.hasOwnProperty(t.value)) {
        return CONSTANTS[t.value];
      }
      if (FUNCTIONS.hasOwnProperty(t.value)) {
        var openParen = peek();
        if (!openParen || openParen.type !== "(") return null;
        consume();
        var args = [];
        var maybeClose = peek();
        if (maybeClose && maybeClose.type === ")") return null;
        while (true) {
          var arg = parseExpression();
          if (arg === null) return null;
          args.push(arg);
          var sep = peek();
          if (sep && sep.type === ",") {
            consume();
            continue;
          }
          if (sep && sep.type === ")") {
            consume();
            break;
          }
          return null;
        }
        var fn = FUNCTIONS[t.value];
        if ((t.value === "pow" && args.length !== 2) || (t.value !== "pow" && t.value !== "min" && t.value !== "max" && args.length !== 1)) {
          return null;
        }
        return fn.apply(null, args);
      }
      return null;
    }

    return null;
  }

  var result = parseExpression();
  if (result === null || pos !== tokens.length) return null;

  var rawValue = cleanNumberString(result);
  if (rawValue === null) return null;

  return {
    expression: expr,
    rawValue: rawValue,
    value: formatDisplayNumber(rawValue)
  };
}
