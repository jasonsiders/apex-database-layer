/**
 * @description Reads and checks the query definition that `c-soql-query-editor` saves for `InvocableSoql`: its slot
 * inputs, condition logic, condition fields, and the fields All Fields selections store.
 */
import { parsePath } from "c/flowResourceMenu";
import { getAllFieldsPath } from "c/soqlFieldMenu";

// Mirrors InvocableSoql.Input's slots: 5 of each, named by type, ex: text1 or numberCollection3
export const SLOT_COUNT = 5;
export const RECORD_SLOT_PREFIX = "recordCollection";
export const SLOT_PREFIXES = {
	Boolean: "boolean",
	Date: "date",
	DateTime: "dateTime",
	Number: "number",
	String: "text",
	Time: "time"
};
const COMPARISONS = ["LESS_THAN", "GREATER_THAN", "LESS_OR_EQUAL", "GREATER_OR_EQUAL"];
// The operators each kind of field offers, in Get Records' order
export const OPERATORS = {
	boolean: ["EQUALS", "NOT_EQUALS"],
	id: ["EQUALS", "NOT_EQUALS", "IN", "NOT_IN", "IS_NULL"],
	multipicklist: ["INCLUDES", "EXCLUDES", "EQUALS", "NOT_EQUALS", "IS_NULL"],
	ordered: ["EQUALS", "NOT_EQUALS", ...COMPARISONS, "IN", "NOT_IN", "IS_NULL"],
	text: ["EQUALS", "NOT_EQUALS", "CONTAINS", "STARTS_WITH", "ENDS_WITH", "LIKE", "IN", "NOT_IN", "IS_NULL"],
	// Flow has no Time collections, so Time fields can't use IN
	time: ["EQUALS", "NOT_EQUALS", ...COMPARISONS, "IS_NULL"]
};
// Like Get Records, Is Null takes True or False: False finds the records whose field has a value
const NULL_CHECK_FIELD = { type: "BOOLEAN" };
const KINDS = {
	BOOLEAN: "boolean",
	CURRENCY: "ordered",
	DATE: "ordered",
	DATETIME: "ordered",
	DOUBLE: "ordered",
	ID: "id",
	INTEGER: "ordered",
	LONG: "ordered",
	MULTIPICKLIST: "multipicklist",
	PERCENT: "ordered",
	REFERENCE: "id",
	TIME: "time"
};

/**
 * @description Names a slot type's slots, ex: `text1` to `text5`, matching `InvocableSoql.Input`
 * @param {String} prefix The slot type, ex: `text`
 * @returns {Array} The slot names
 */
export function toSlotNames(prefix) {
	return Array.from({ length: SLOT_COUNT }, (_, index) => `${prefix}${index + 1}`);
}

/**
 * @description Checks a saved limit or offset against its input's bounds; a fraction fails, since Apex reads them as
 * Integers
 * @param {String} key The input's `data-name`
 * @param {Number} value The saved number, or null
 * @param {Object} range `{ min, max, errorString }`
 * @returns {Object} An error, or null
 */
export function validateRange(key, value, range) {
	const isValid = value == null || (Number.isInteger(value) && value >= range.min && value <= range.max);
	return isValid ? null : { key, errorString: range.errorString };
}

/**
 * @description Whether custom logic mixes AND and OR without parentheses, ex: `1 OR 2 AND 3`, which SOQL rejects
 * @param {String} logic The custom logic
 * @returns {Boolean} True if any one level of parentheses has both AND and OR
 */
export function hasMixedOperators(logic) {
	const tokens = logic.toUpperCase().match(/AND|OR|\(|\)/g) ?? [];
	const levels = [new Set()];
	let isMixed = false;
	for (const token of tokens) {
		isMixed = addOperatorToken(levels, token) || isMixed;
	}
	return isMixed;
}

/**
 * @description Whether custom logic is well formed: operands, ex: `1`, `NOT 1`, or `(1 OR 2)`, joined by AND or OR,
 * with balanced parentheses, since SOQL fails every query that isn't
 * @param {String} logic The custom logic
 * @returns {Boolean} True if well formed
 */
export function isWellFormed(logic) {
	const tokens = logic.toUpperCase().match(/\d+|AND|OR|NOT|\(|\)/g) ?? [];
	const start = { depth: 0, isOperandNext: true, isValid: true };
	const end = tokens.reduce(readLogicToken, start);
	return end.isValid && !end.isOperandNext && end.depth === 0;
}

/**
 * @description Whether SOQL takes custom logic: only condition numbers, AND, OR, NOT, and parentheses, well formed,
 * naming each condition exactly, since a condition the logic leaves out doesn't apply, with AND and OR in separate
 * parentheses
 * @param {String} logic The custom logic
 * @param {Number} conditionCount How many conditions the query has
 * @returns {Boolean} True if valid
 */
export function isValidLogic(logic, conditionCount) {
	// \d, not \d+: the group repeats anyway, and \d+ in a repeated group backtracks exponentially on long digit runs
	const isValidText = /^(\s|\d|AND|OR|NOT|\(|\))*$/i.test(logic);
	return isValidText && isWellFormed(logic) && namesEachCondition(logic, conditionCount) && !hasMixedOperators(logic);
}

/**
 * @description The field whose type a condition's value takes: a boolean for Is Null, else the condition's field
 * @param {Object} field The condition's field
 * @param {String} operator The condition's operator
 * @returns {Object} The field, or a stand-in boolean field
 */
export function toValueField(field, operator) {
	return operator === "IS_NULL" ? NULL_CHECK_FIELD : field;
}

/**
 * @description The kind of field, which picks its operators and value type
 * @param {Object} field The field, from `InvocableSoql.getFields`
 * @returns {String} A key of `OPERATORS`
 */
export function toKind(field) {
	return KINDS[field?.type] ?? "text";
}

/**
 * @description Parses the saved definition, filling in anything it lacks
 * @param {String} json The `queryDefinition` input's value
 * @returns {Object} The definition
 */
export function parseDefinition(json) {
	const parsed = parseJson(json);
	// The editor shows Id in its fixed first row, and the query always selects it
	const fields = (parsed.fields ?? []).filter((field) => field !== "Id");
	return { conditions: [], orderBy: [], ...parsed, fields };
}

/**
 * @description Drops the stored fields an All Fields selection already stores, ex: Account.Name beside Account.*
 * @param {Array} fields The stored fields, with null for rows not yet picked
 * @returns {Array} The fields to keep
 */
export function dropCoveredFields(fields) {
	const allFieldsPaths = toCoveredPaths(fields);
	const coveredPaths = new Set(allFieldsPaths);
	return fields.filter((field) => !isCoveredField(field, coveredPaths));
}

/**
 * @description Whether custom logic names conditions 1 through the last, each at least once, and no others
 * @param {String} logic The custom logic
 * @param {Number} conditionCount How many conditions the query has
 * @returns {Boolean} True if the logic's numbers are exactly the conditions'
 */
function namesEachCondition(logic, conditionCount) {
	const numbers = (logic.match(/\d+/g) ?? []).map(Number);
	const namedNumbers = new Set(numbers);
	const expectedNumbers = Array.from({ length: conditionCount }, (_, index) => index + 1);
	return namedNumbers.size === conditionCount && expectedNumbers.every((number) => namedNumbers.has(number));
}

/**
 * @description Reads one AND, OR, or parenthesis of custom logic: `(` opens a level, `)` closes one, and AND or OR
 * joins the innermost open level
 * @param {Array} levels The operators each open level of parentheses has, innermost last
 * @param {String} token `AND`, `OR`, `(`, or `)`
 * @returns {Boolean} True if the innermost open level now has both AND and OR
 */
function addOperatorToken(levels, token) {
	if (token === "(") {
		levels.push(new Set());
	} else if (token === ")") {
		levels.pop();
	} else {
		levels.at(-1)?.add(token);
	}
	return levels.at(-1)?.size > 1;
}

/**
 * @description Reads one token of custom logic: an operand must come where one is expected, and a parenthesis must
 * never close more than have opened
 * @param {Object} state `{ depth, isOperandNext, isValid }` after the tokens before it
 * @param {String} token A condition number, `AND`, `OR`, `NOT`, `(`, or `)`
 * @returns {Object} The state after the token
 */
function readLogicToken(state, token) {
	const isOperand = token === "NOT" || token === "(" || /^\d+$/.test(token);
	const opened = token === "(" ? 1 : 0;
	const closed = token === ")" ? 1 : 0;
	const depth = state.depth + opened - closed;
	const isValid = state.isValid && isOperand === state.isOperandNext && depth >= 0;
	const isOperandNext = ["AND", "OR", "NOT", "("].includes(token);
	return { depth, isOperandNext, isValid };
}

/**
 * @description Parses the saved definition's JSON
 * @param {String} json The `queryDefinition` input's value, or blank
 * @returns {Object} The parsed definition, or an empty one if the JSON is blank or invalid
 */
function parseJson(json) {
	try {
		return JSON.parse(json || "{}");
	} catch {
		// A definition edited by hand into invalid JSON starts over, rather than breaking the editor
		return {};
	}
}

/**
 * @description Whether an All Fields selection stores the field already, ex: Account.Name beside Account.*
 * @param {String} field A stored field, or null for a row not yet picked
 * @param {Set} coveredPaths The paths All Fields selections store
 * @returns {Boolean} True if the field is redundant
 */
function isCoveredField(field, coveredPaths) {
	const parentPath = field == null ? null : parsePath(field).parentPath;
	return getAllFieldsPath(field) == null && coveredPaths.has(parentPath);
}

/**
 * @description The paths whose fields All Fields selections store, ex: `["", "Account"]` for `*` and `Account.*`
 * @param {Array} fields The stored fields, with null for rows not yet picked
 * @returns {Array} The paths
 */
function toCoveredPaths(fields) {
	return fields.map(getAllFieldsPath).filter((path) => path != null);
}
