import { api, wire } from "lwc";
import getObjects from "@salesforce/apex/InvocableSoql.getObjects";
import isSystemModeWithoutSharing from "@salesforce/apex/InvocableSoql.isSystemModeWithoutSharing";
import {
	DATE_LITERAL_PATTERN,
	GLOBAL_CONSTANTS,
	REFERENCE,
	REQUIRED_ERROR,
	compareLabels,
	toBooleanConstant
} from "c/flowResourceMenu";
import FlowPropertyEditor, { ACCESS_LEVELS, NONE_OPTION } from "c/flowPropertyEditor";
import { resolveField } from "c/soqlFieldMenu";
import {
	OPERATORS,
	RECORD_SLOT_PREFIX,
	SLOT_COUNT,
	SLOT_PREFIXES,
	dropCoveredFields,
	isValidLogic,
	parseDefinition,
	toKind,
	toSlotNames,
	toValueField,
	validateRange
} from "./soqlQueryDefinition";

const USER_MODE_HELP = "User Mode gets only the records and fields the running user can see.";
const SYSTEM_MODE_OPT_IN =
	"Any System Mode runs only once an admin sets the InvocableSoqlSystemMode Database Layer Parameter's Value to true.";
/**
 * @description Says a System Mode is off in this org, and how to turn it on
 * @param {String} mode The mode that's off, ex: "System Mode With Sharing"
 * @param {String} value The parameter value that turns it on
 * @returns {String} The help sentence
 */
const describeDisabledMode = (mode, value) =>
	`${mode} is off in this org: to enable it, in Setup > Custom Metadata Types, create or edit the InvocableSoqlSystemModeWithoutSharing Database Layer Parameter and set its Value to ${value}.`;
/**
 * @description Builds a System Mode's Access Level options and help, once, so a re-read that finds the same mode
 * leaves the combobox as it is
 * @param {String} label System Mode's label, ex: "System Mode With Sharing"
 * @param {String} help The Access Level help, which gets the opt-in sentence appended
 * @returns {Object} The combobox `options` and `help`
 */
const initSystemMode = (label, help) => ({
	help: `${help} ${SYSTEM_MODE_OPT_IN}`,
	options: ACCESS_LEVELS.map((level) => ({ ...level, label: level.value === "SYSTEM_MODE" ? label : level.label }))
});
const WITH_SHARING_OFF_HELP = describeDisabledMode("System Mode With Sharing", "false");
const WITHOUT_SHARING_OFF_HELP = describeDisabledMode("System Mode Without Sharing, which gets every record,", "true");
// System Mode's label and help when the InvocableSoqlSystemModeWithoutSharing parameter makes it ignore sharing, and
// when it doesn't; the help names only the mode the org allows, and how to enable the other
const SYSTEM_MODE_WITHOUT_SHARING = initSystemMode(
	"System Mode Without Sharing",
	`${USER_MODE_HELP} System Mode Without Sharing ignores object and field permissions and sharing, so it gets every record. ${WITH_SHARING_OFF_HELP}`
);
const SYSTEM_MODE_WITH_SHARING = initSystemMode(
	"System Mode With Sharing",
	`${USER_MODE_HELP} System Mode With Sharing ignores object and field permissions, but gets only records the user can see. ${WITHOUT_SHARING_OFF_HELP}`
);
// Until the parameter is read, or if it can't be, since guessing would mislabel SYSTEM_MODE
const UNKNOWN_SYSTEM_MODE = initSystemMode(
	"System Mode",
	`${USER_MODE_HELP} System Mode ignores object and field permissions; the InvocableSoqlSystemModeWithoutSharing Database Layer Parameter decides whether it also ignores sharing.`
);
/**
 * @description Picks System Mode's Access Level options and help for the org's sharing parameter
 * @param {Boolean} isWithoutSharing Whether SYSTEM_MODE ignores sharing, or null if that's unknown
 * @returns {Object} The combobox `options` and `help`
 */
const toSystemMode = (isWithoutSharing) => {
	const knownMode = isWithoutSharing ? SYSTEM_MODE_WITHOUT_SHARING : SYSTEM_MODE_WITH_SHARING;
	return typeof isWithoutSharing === "boolean" ? knownMode : UNKNOWN_SYSTEM_MODE;
};
const CUSTOM = "CUSTOM";
// Condition Requirements for a query without a WHERE clause
const NO_FILTER = "NONE";
const DATE_LITERALS = [
	"TODAY",
	"YESTERDAY",
	"TOMORROW",
	"THIS_WEEK",
	"LAST_WEEK",
	"NEXT_WEEK",
	"THIS_MONTH",
	"LAST_MONTH",
	"NEXT_MONTH",
	"LAST_90_DAYS",
	"NEXT_90_DAYS",
	"THIS_QUARTER",
	"LAST_QUARTER",
	"NEXT_QUARTER",
	"THIS_YEAR",
	"LAST_YEAR",
	"NEXT_YEAR"
].map((value) => ({ label: value, value, icon: "utility:event" }));
const DIRECTIONS = [
	{ label: "Ascending", value: "ASCENDING" },
	{ label: "Descending", value: "DESCENDING" }
];
// Like Get Records, the first Sort Order also offers Not Sorted, which removes the sort
const NOT_SORTED = "NOT_SORTED";
const FIRST_DIRECTIONS = [{ label: "Not Sorted", value: NOT_SORTED }, ...DIRECTIONS];
// The row an unsorted query shows, so Sort Order reads Not Sorted
const UNSORTED_ROW = { field: null, direction: NOT_SORTED };
// Flow types for each field type; the rest are text
const FLOW_TYPES = {
	BOOLEAN: "Boolean",
	CURRENCY: "Number",
	DATE: "Date",
	DATETIME: "DateTime",
	DOUBLE: "Number",
	INTEGER: "Number",
	LONG: "Number",
	PERCENT: "Number",
	TIME: "Time"
};
// Flow saves Boolean and blank literals as global constants; the definition holds their text. A Map, since typed text
// like "toString" would read an inherited property of an object
const GLOBAL_CONSTANT_ENTRIES = GLOBAL_CONSTANTS.map((constant) => [constant.value, constant.text]);
const GLOBAL_CONSTANT_VALUES = new Map(GLOBAL_CONSTANT_ENTRIES);
const LOGIC_OPTIONS = [
	{ label: "All Conditions Are Met (AND)", value: "AND" },
	{ label: "Any Condition Is Met (OR)", value: "OR" },
	{ label: "Custom Condition Logic Is Met", value: CUSTOM }
];
// Wording follows Flow Builder's Get Records
const OPERATOR_LABELS = {
	CONTAINS: "Contains",
	ENDS_WITH: "Ends With",
	EQUALS: "Equals",
	EXCLUDES: "Excludes",
	GREATER_OR_EQUAL: "Greater Than or Equal",
	GREATER_THAN: "Greater Than",
	IN: "In",
	INCLUDES: "Includes",
	IS_NULL: "Is Null",
	LESS_OR_EQUAL: "Less Than or Equal",
	LESS_THAN: "Less Than",
	LIKE: "Like",
	NOT_EQUALS: "Does Not Equal",
	NOT_IN: "Not In",
	STARTS_WITH: "Starts With"
};
// Operators that take a collection, and those that take INCLUDES or EXCLUDES picklist values
const COLLECTION_OPERATORS = ["IN", "NOT_IN"];
const MULTI_VALUE_OPERATORS = ["INCLUDES", "EXCLUDES"];
// A condition row not yet filled in
const NEW_CONDITION = { field: null, operator: null };
// Like Get Records, a blank value checks whether the field is blank; elsewhere a blank wouldn't match what it does there
const BLANK_VALUE_OPERATORS = ["EQUALS", "NOT_EQUALS"];
/**
 * @description Builds the combobox options for a kind's operators
 * @param {Array} operators The operators, ex: `["EQUALS", "NOT_EQUALS"]`
 * @returns {Array} The options, labeled like Get Records
 */
const toOperatorOptions = (operators) =>
	operators.map((operator) => ({ label: OPERATOR_LABELS[operator], value: operator }));
// Combobox options for each kind's operators, built once
const OPERATOR_OPTION_ENTRIES = Object.entries(OPERATORS).map(([kind, operators]) => [
	kind,
	toOperatorOptions(operators)
]);
const OPERATOR_OPTIONS = Object.fromEntries(OPERATOR_OPTION_ENTRIES);
const RECORD_SLOTS = toSlotNames(RECORD_SLOT_PREFIX);
// The Limit and Offset inputs' bounds, whose errors replace the inputs' own; SOQL rejects an offset over 2,000
const ROW_LIMIT_RANGE = { min: 1, max: 50000, errorString: "Enter a whole-number limit from 1 to 50,000." };
const ROW_OFFSET_RANGE = {
	min: 0,
	max: 2000,
	errorString: "Enter a whole-number offset from 0 to 2,000, the most SOQL can skip."
};
const USAGES = [
	NONE_OPTION,
	{ label: "All Rows (include deleted and archived records)", value: "ALL_ROWS" },
	{ label: "For Update (lock the records for this transaction)", value: "FOR_UPDATE" }
];
/**
 * @description Copies a list without one of its items
 * @param {Array} items The list
 * @param {Number} index The position of the item to leave out
 * @returns {Array} The other items, in order
 */
const removeItem = (items, index) => items.filter((_, position) => position !== index);

/**
 * @description Custom Property Editor for `SOQL: Get Record(s)` (`InvocableSoql`). Mirrors Flow Builder's Get Records:
 * pick an object, filter it by conditions on its own or its parents' fields, sort it, and choose fields to store, plus
 * the query options Get Records lacks. Saves the query as JSON in `queryDefinition`, and each value that comes from a
 * resource to a free slot input of its type, which the query names.
 */
export default class SoqlQueryEditor extends FlowPropertyEditor {
	_accessLevelHelp = UNKNOWN_SYSTEM_MODE.help;
	_accessLevels = UNKNOWN_SYSTEM_MODE.options;
	_definition = parseDefinition();
	// Each condition's field, once resolved
	_fieldsByPath = {};
	// Once Flow Builder validates, errors track each change, so a fixed problem's error clears
	_hasValidated = false;
	_isCustomLogic = false;
	_objects = [];
	_rowLimitRange = ROW_LIMIT_RANGE;
	_rowOffsetRange = ROW_OFFSET_RANGE;
	// The JSON this editor last saved, so Flow Builder echoing it back doesn't reset rows still being filled in
	_savedJson;
	_usages = USAGES;

	/**
	 * @description Labels System Mode by the org's sharing parameter
	 */
	connectedCallback() {
		this._labelSystemMode();
	}

	/**
	 * @description Shows each input's error in the input itself, styled and announced like Flow Builder's own;
	 * condition rows show theirs below the row, since one error can cover its three inputs
	 */
	renderedCallback() {
		const inputs = this.template.querySelectorAll("[data-error]");
		inputs.forEach((input) => this._showInputError(input));
	}

	// **** GETTERS **** //
	get accessLevel() {
		return this._values.accessLevel?.value ?? "USER_MODE";
	}

	get conditionLogic() {
		return this._definition.conditionLogic;
	}

	get conditions() {
		return this._definition.conditions.map((condition, index) => this._initCondition(condition, index));
	}

	get errors() {
		return this._errors;
	}

	/**
	 * @description Whether condition rows show the AND/OR or number column; a lone AND or OR row has nothing to show
	 * @returns {Boolean} True for custom logic, or more than one condition
	 */
	get hasConditionPrefix() {
		return this.isCustomLogic || this._definition.conditions.length > 1;
	}

	get fields() {
		return this._definition.fields.map((field, index) => ({
			key: `${index}:${field}`,
			index,
			value: field,
			storedFields: this._findOtherFields(index)
		}));
	}

	get isCustomLogic() {
		return this.logicMode === CUSTOM;
	}

	get isFiltered() {
		return this.logicMode !== NO_FILTER;
	}

	/**
	 * @description The Condition Requirements choice: AND or OR as saved, or no filter when there are no conditions;
	 * anything else is custom logic, which stays chosen once picked even when its text reads AND or OR
	 * @returns {String} `NONE`, `AND`, `OR`, or `CUSTOM`
	 */
	get logicMode() {
		const logic = this._definition.conditionLogic?.trim()?.toUpperCase() || "AND";
		const isPreset = logic === "AND" || logic === "OR";
		const presetMode = this._definition.conditions.length ? logic : NO_FILTER;
		return isPreset && !this._isCustomLogic ? presetMode : CUSTOM;
	}

	get logicOptions() {
		const objectLabel = this._getObjectLabel();
		const noFilterOption = { label: `None—Get All ${objectLabel} Records`, value: NO_FILTER };
		return [noFilterOption, ...LOGIC_OPTIONS];
	}

	get objectApiName() {
		return this._definition.objectApiName;
	}

	get objectOptions() {
		return this._objects;
	}

	/**
	 * @description Whether the query has sort rows; with none, the editor shows one Not Sorted row
	 * @returns {Boolean} True once a sort order is picked
	 */
	get isSorted() {
		return this._definition.orderBy.length > 0;
	}

	/**
	 * @description The sort rows for the template, or the Not Sorted row when there are none
	 * @returns {Array} The rows
	 */
	get orderBy() {
		const sortOrders = this.isSorted ? this._definition.orderBy : [UNSORTED_ROW];
		return sortOrders.map((sortOrder, index) => this._initSortOrder(sortOrder, index));
	}

	get rowLimit() {
		return this._definition.rowLimit;
	}

	get rowOffset() {
		return this._definition.rowOffset;
	}

	get sectionLabels() {
		const label = this._getObjectLabel();
		return {
			filter: `Filter ${label} Records`,
			sort: `Sort and Limit ${label} Records`,
			fields: `Select ${label} Fields to Store`
		};
	}

	get usage() {
		return this._definition.usage ?? "";
	}

	// **** API SETTERS **** //
	/**
	 * @description From Flow Builder: the action's saved input values, re-sent after every change
	 * @type {Array}
	 */
	@api
	get inputVariables() {
		return this._inputVariables;
	}
	set inputVariables(value) {
		this._inputVariables = value ?? [];
		this._values = this._initValues();
		this._applyDefinition();
	}

	// **** API METHODS **** //
	/**
	 * @description Flow Builder calls this when the panel closes and before saving; any error badges the element and
	 * blocks activation, so only queries the action can't run are flagged
	 * @returns {Array} `{ key, errorString }` for each problem; empty when the query is valid
	 */
	@api
	validate() {
		this._hasValidated = true;
		return this._refreshErrors();
	}

	// **** WIRED **** //
	/**
	 * @description Lists the objects the running user can query, by label like Get Records
	 * @param {Object} response The wire's `{ data, error }`
	 */
	@wire(getObjects)
	wiredObjects(response) {
		const options = (response?.data ?? []).map((object) => ({
			label: object.label,
			value: object.apiName,
			description: object.apiName,
			icon: "utility:record"
		}));
		this._objects = options.sort(compareLabels);
	}

	// **** HANDLERS **** //
	/**
	 * @description Reads the sharing parameter again before the options open, since an admin may have changed it
	 * since the editor opened, ex: by following the help
	 */
	handleAccessLevelFocus() {
		this._labelSystemMode();
	}

	/**
	 * @description Saves the access level
	 * @param {CustomEvent} event Change on the access level combobox
	 */
	handleAccessLevelChange(event) {
		this._saveInput("accessLevel", event.detail.value, "String");
	}

	/**
	 * @description Adds an empty condition; like Get Records, custom logic stays as typed, and validation flags it
	 * until it names the new condition
	 */
	handleAddCondition() {
		const conditions = [...this._definition.conditions, NEW_CONDITION];
		this._updateDefinition({ conditions });
	}

	/**
	 * @description Adds an empty field to store
	 */
	handleAddField() {
		this._updateDefinition({ fields: [...this._definition.fields, null] });
	}

	/**
	 * @description Adds an empty sort field
	 */
	handleAddSort() {
		this._updateDefinition({ orderBy: [...this._definition.orderBy, { field: null }] });
	}

	/**
	 * @description Saves a condition's field, resetting its operator and value, which may not suit the new field
	 * @param {CustomEvent} event Change on a condition's field path: `{ value, field }`
	 */
	handleConditionFieldChange(event) {
		const index = Number(event.target.dataset.index);
		const { value, field } = event.detail;
		this._fieldsByPath = { ...this._fieldsByPath, [value]: field };
		this._releaseSlot(this._definition.conditions[index]);
		const operator = value ? OPERATORS[toKind(field)][0] : null;
		this._replaceCondition(index, { field: value, operator });
	}

	/**
	 * @description Saves a condition's value: a resource goes to a slot input; anything else stays in the definition
	 * @param {CustomEvent} event Change on a condition's value picker: `{ value, valueDataType, objectType }`
	 */
	handleConditionValueChange(event) {
		const index = Number(event.target.dataset.index);
		const { value, valueDataType, objectType } = event.detail;
		const condition = this._definition.conditions[index];
		const isReference = valueDataType === REFERENCE;
		if (isReference) {
			this._saveSlotValue(index, value, objectType);
		} else {
			this._releaseSlot(condition);
			const literal = this._initLiteral(condition, value);
			this._replaceCondition(index, literal);
		}
	}

	/**
	 * @description Saves custom condition logic, ex: `1 AND (2 OR 3)`
	 * @param {CustomEvent} event Change on the condition logic input
	 */
	handleCustomLogicChange(event) {
		this._updateDefinition({ conditionLogic: event.detail.value });
	}

	/**
	 * @description Saves a field to store, dropping any the rows' All Fields selections already store
	 * @param {CustomEvent} event Change on a field path: `{ value }`
	 */
	handleFieldChange(event) {
		const index = Number(event.target.dataset.index);
		const fields = [...this._definition.fields];
		fields[index] = event.detail.value;
		const keptFields = dropCoveredFields(fields);
		this._updateDefinition({ fields: keptFields });
	}

	/**
	 * @description Saves the row limit, or removes it when cleared
	 * @param {CustomEvent} event Change on the limit input
	 */
	handleLimitChange(event) {
		const rowLimit = this._toNumber(event.detail.value);
		this._updateDefinition({ rowLimit });
	}

	/**
	 * @description Switches between no filter, AND, OR, and custom logic; no filter removes every condition, and its
	 * slots
	 * @param {CustomEvent} event Change on the condition requirements combobox
	 */
	handleLogicChange(event) {
		const mode = event.detail.value;
		this._isCustomLogic = mode === CUSTOM;
		if (mode === NO_FILTER) {
			this._releaseAllSlots();
			this._updateDefinition({ conditions: [], conditionLogic: "AND" });
		} else {
			this._filterBy(mode);
		}
	}

	/**
	 * @description Switches the object, starting the query over, since its fields belong to the old object
	 * @param {CustomEvent} event Change on the object picker
	 */
	handleObjectChange(event) {
		const objectApiName = event.detail.value;
		if (objectApiName !== this.objectApiName) {
			this._startQuery(objectApiName);
		}
	}

	/**
	 * @description Saves the row offset, or removes it when cleared
	 * @param {CustomEvent} event Change on the offset input
	 */
	handleOffsetChange(event) {
		const rowOffset = this._toNumber(event.detail.value);
		this._updateDefinition({ rowOffset });
	}

	/**
	 * @description Saves a condition's operator, clearing a value that doesn't suit it, ex: text for IN
	 * @param {CustomEvent} event Change on a condition's operator combobox
	 */
	handleOperatorChange(event) {
		const index = Number(event.target.dataset.index);
		const condition = this._definition.conditions[index];
		const operator = event.detail.value;
		const field = this._fieldsByPath[condition.field];
		const isSameValueType = this._getValueKey(field, operator) === this._getValueKey(field, condition.operator);
		if (!isSameValueType) {
			this._releaseSlot(condition);
		}
		const clearedCondition = { field: condition.field, operator };
		this._replaceCondition(index, isSameValueType ? { ...condition, operator } : clearedCondition);
	}

	/**
	 * @description Removes a condition, and its slot input
	 * @param {Event} event Click on a condition's remove button
	 */
	handleRemoveCondition(event) {
		const index = Number(event.target.dataset.index);
		this._releaseSlot(this._definition.conditions[index]);
		const conditions = removeItem(this._definition.conditions, index);
		const conditionLogic = this._renumberLogic(index + 1);
		this._updateDefinition({ conditions, conditionLogic });
	}

	/**
	 * @description Removes a field to store
	 * @param {Event} event Click on a field's remove button
	 */
	handleRemoveField(event) {
		const index = Number(event.target.dataset.index);
		const fields = removeItem(this._definition.fields, index);
		this._updateDefinition({ fields });
	}

	/**
	 * @description Removes a sort field
	 * @param {Event} event Click on a sort field's remove button
	 */
	handleRemoveSort(event) {
		const index = Number(event.target.dataset.index);
		const orderBy = removeItem(this._definition.orderBy, index);
		this._updateDefinition({ orderBy });
	}

	/**
	 * @description Saves a sort field's field or direction, named by the input's `data-property`; Not Sorted removes
	 * the sort
	 * @param {CustomEvent} event Change on a sort field's input
	 */
	handleSortChange(event) {
		const { index, property } = event.target.dataset;
		const { value } = event.detail;
		if (value === NOT_SORTED) {
			this._updateDefinition({ orderBy: [] });
		} else {
			const position = Number(index);
			this._updateSortOrder(position, { [property]: value });
		}
	}

	/**
	 * @description Saves whether a sort field puts blank values last; unchecked is NULLS FIRST, like Get Records
	 * @param {CustomEvent} event Change on a sort field's Blank values last checkbox
	 */
	handleBlankOrderChange(event) {
		const index = Number(event.target.dataset.index);
		const nullOrder = event.detail.checked ? "NULLS_LAST" : "NULLS_FIRST";
		this._updateSortOrder(index, { nullOrder });
	}

	/**
	 * @description Saves ALL ROWS or FOR UPDATE, or removes it when None is chosen
	 * @param {CustomEvent} event Change on the rows combobox
	 */
	handleUsageChange(event) {
		this._updateDefinition({ usage: event.detail.value || null });
	}

	// **** PRIVATE **** //
	/**
	 * @description Filters by AND, OR, or custom logic, starting a condition when there are none, like Get Records;
	 * custom logic starts as AND of every condition
	 * @param {String} mode `AND`, `OR`, or `CUSTOM`
	 */
	_filterBy(mode) {
		const existingConditions = this._definition.conditions;
		const conditions = existingConditions.length ? existingConditions : [NEW_CONDITION];
		const numbers = conditions.map((condition, index) => index + 1);
		const conditionLogic = mode === CUSTOM ? numbers.join(" AND ") : mode;
		this._updateDefinition({ conditions, conditionLogic });
	}

	/**
	 * @description Finds the lowest slot of a type that no other condition uses
	 * @param {String} prefix The slot type, ex: `text` or `recordCollection`
	 * @param {Number} index The condition taking the slot, whose own slot counts as free
	 * @returns {String} The slot's name, or null when all of them are taken
	 */
	_findFreeSlot(prefix, index) {
		const usedSlots = removeItem(this._definition.conditions, index).map((condition) => condition.slot);
		return toSlotNames(prefix).find((name) => !usedSlots.includes(name)) ?? null;
	}

	/**
	 * @description Lists the fields other rows store, including the fixed Id row, so a row's picker doesn't offer
	 * them again
	 * @param {Number} index The row
	 * @returns {Array} Id and the other rows' fields, with null for rows not yet picked
	 */
	_findOtherFields(index) {
		const otherFields = removeItem(this._definition.fields, index);
		return ["Id", ...otherFields];
	}

	/**
	 * @description Builds a sort row for the template; only the first offers Not Sorted, so only later rows remove
	 * @param {Object} sortOrder The sort field, or the unsorted row
	 * @param {Number} index The row
	 * @returns {Object} The row
	 */
	_initSortOrder(sortOrder, index) {
		const direction = sortOrder.direction ?? "ASCENDING";
		return {
			...sortOrder,
			key: `${index}:${sortOrder.field}`,
			index,
			direction,
			directionOptions: index === 0 ? FIRST_DIRECTIONS : DIRECTIONS,
			removeClass: index > 0 ? "editor-row-remove" : "editor-row-remove slds-hidden",
			isBlankLast: sortOrder.nullOrder === "NULLS_LAST",
			errorMessage: this._errors[`sortOrder-${index}`]
		};
	}

	/**
	 * @description Merges changes into a sort field, creating the first when the query was unsorted, then saves
	 * @param {Number} index The row
	 * @param {Object} changes The properties to change, ex: `{ direction: "DESCENDING" }`
	 */
	_updateSortOrder(index, changes) {
		const orderBy = [...this._definition.orderBy];
		orderBy[index] = { ...orderBy[index], ...changes };
		this._updateDefinition({ orderBy });
	}

	/**
	 * @description Reads whether SYSTEM_MODE ignores sharing, fresh when the editor opens and when Access Level gets
	 * focus, since an admin can change the parameter while Flow Builder is open; until it's known, or if it can't be
	 * read, it's "System Mode"
	 */
	async _labelSystemMode() {
		try {
			const isWithoutSharing = await isSystemModeWithoutSharing();
			const systemMode = toSystemMode(isWithoutSharing);
			this._applySystemMode(systemMode);
		} catch (error) {
			// Guessing would mislabel SYSTEM_MODE, so the label and help stay plain
			this._applySystemMode(UNKNOWN_SYSTEM_MODE);
		}
	}

	/**
	 * @description Reads the saved query definition, unless it's the JSON this editor last saved
	 */
	_applyDefinition() {
		const json = this._values.queryDefinition?.value;
		if (json !== this._savedJson) {
			this._savedJson = json;
			this._definition = parseDefinition(json);
			this._resolveFields();
		}
	}

	/**
	 * @description Shows System Mode's label and the Access Level help for the org's sharing
	 * @param {Object} systemMode The options and help, from `toSystemMode`
	 */
	_applySystemMode(systemMode) {
		this._accessLevels = systemMode.options;
		this._accessLevelHelp = systemMode.help;
	}

	/**
	 * @description The chosen object's label, for the section headings and None option
	 * @returns {String} The label, or the API name until the objects load
	 */
	_getObjectLabel() {
		const objectOption = this._objects.find((candidate) => candidate.value === this.objectApiName);
		return objectOption?.label ?? this.objectApiName;
	}

	/**
	 * @description The value input a field and operator need; conditions whose operator changes keep their value only
	 * when this stays the same
	 * @param {Object} field The condition's field
	 * @param {String} operator The condition's operator
	 * @returns {String} A key for the value's type and shape
	 */
	_getValueKey(field, operator) {
		const target = this._initTarget(field, operator);
		return target ? `${target.type}:${target.isCollection}:${target.isPicklistOnly}` : null;
	}

	/**
	 * @description Combines a condition with what its row shows: operators, value input, and saved value
	 * @param {Object} condition The saved condition
	 * @param {Number} index The condition's position
	 * @returns {Object} The row, ready for the template
	 */
	_initCondition(condition, index) {
		const field = this._fieldsByPath[condition.field];
		const operatorOptions = condition.field ? OPERATOR_OPTIONS[toKind(field)] : [];
		const target = this._initTarget(field, condition.operator);
		const slotValue = condition.slot ? this._values[condition.slot]?.value : null;
		const literal = condition.dateLiteral ?? condition.values?.[0] ?? condition.value;
		// Like Get Records, later rows read AND or OR, and custom logic numbers every row
		const joiner = index > 0 ? this.logicMode : "";
		return {
			key: `${index}:${condition.field}`,
			index,
			prefix: this.isCustomLogic ? String(index + 1) : joiner,
			field: condition.field,
			isOperatorDisabled: !condition.field,
			operator: condition.operator,
			operatorOptions,
			isValueDisabled: !target,
			target: target ?? {},
			value: slotValue ?? literal,
			valueDataType: slotValue ? REFERENCE : "String",
			errorMessage: condition.error ?? this._errors[`condition-${index}`]
		};
	}

	/**
	 * @description Saves a typed or picked value in the definition: a date literal, an INCLUDES or EXCLUDES value, a
	 * boolean, or any other literal
	 * @param {Object} condition The condition
	 * @param {String} value The value, or null to clear it
	 * @returns {Object} The condition, with the value
	 */
	_initLiteral(condition, value) {
		const fieldType = toValueField(this._fieldsByPath[condition.field], condition.operator)?.type;
		// A typed boolean saves in lowercase, ex: TRUE as true, which is all Apex's JSON parser reads
		const constant = fieldType === "BOOLEAN" ? (toBooleanConstant(value) ?? value) : value;
		const text = GLOBAL_CONSTANT_VALUES.get(constant) ?? value;
		const isDateField = ["DATE", "DATETIME"].includes(fieldType);
		const isDateLiteral = isDateField && DATE_LITERAL_PATTERN.test(text ?? "");
		const isMultiValue = MULTI_VALUE_OPERATORS.includes(condition.operator);
		const blankCondition = { field: condition.field, operator: condition.operator };
		const literalValue = isMultiValue ? { values: [text] } : { value: text };
		const savedValue = isDateLiteral ? { dateLiteral: text } : literalValue;
		return text == null ? blankCondition : { ...blankCondition, ...savedValue };
	}

	/**
	 * @description The value input a condition needs: True or False for Is Null; picklist values only for INCLUDES
	 * and EXCLUDES; a collection for IN and NOT IN, which also takes record collections of the field's object on ID
	 * fields, or of any object on polymorphic lookups; else one value
	 * @param {Object} conditionField The condition's field
	 * @param {String} operator The condition's operator
	 * @returns {Object} Properties for `c-flow-resource-picker`, or null until an operator is picked
	 */
	_initTarget(conditionField, operator) {
		const field = toValueField(conditionField, operator);
		const type = FLOW_TYPES[field?.type] ?? "String";
		const isCollection = COLLECTION_OPERATORS.includes(operator);
		const isDate = type === "Date" || type === "DateTime";
		const picklistValues = isDate ? DATE_LITERALS : (field?.picklistValues ?? []);
		const target = {
			acceptsRecords: isCollection && toKind(field) === "id",
			allowsDateLiterals: isDate,
			isCollection,
			isPicklistOnly: MULTI_VALUE_OPERATORS.includes(operator),
			// The object whose IDs the field holds; a lookup to several objects takes collections of any of them
			objectType: field?.isPolymorphic ? null : field?.referenceTo,
			picklistValues: isCollection ? [] : picklistValues,
			type
		};
		return operator ? target : null;
	}

	/**
	 * @description Finds the query's problems, and shows each by its input
	 * @returns {Array} `{ key, errorString }` for each problem; empty when the query is valid
	 */
	_refreshErrors() {
		const objectError = this.objectApiName ? null : { key: "objectApiName", errorString: REQUIRED_ERROR };
		const conditionErrors = this._definition.conditions.map((condition, index) =>
			this._validateCondition(condition, index)
		);
		const logicError = this._validateLogic();
		const usageError = this._validateUsage();
		const sortErrors = this._definition.orderBy.map((sortOrder, index) =>
			this._validateSortOrder(sortOrder, index)
		);
		const limitError = validateRange("rowLimit", this.rowLimit, ROW_LIMIT_RANGE);
		const offsetError = validateRange("rowOffset", this.rowOffset, ROW_OFFSET_RANGE);
		const checks = [
			objectError,
			...conditionErrors,
			logicError,
			...sortErrors,
			limitError,
			offsetError,
			usageError
		];
		return this._setErrors(checks);
	}

	/**
	 * @description Removes every condition's slot input, before the conditions are cleared
	 */
	_releaseAllSlots() {
		this._definition.conditions.forEach((condition) => this._releaseSlot(condition));
	}

	/**
	 * @description Removes a condition's slot input, once the condition stops using it
	 * @param {Object} condition The condition
	 */
	_releaseSlot(condition) {
		if (condition?.slot) {
			this._deleteInput(condition.slot);
		}
	}

	/**
	 * @description Renumbers custom logic once a condition is removed: later conditions move up a number, and a
	 * reference to the removed one becomes `?`, which validate() flags
	 * @param {Number} removedNumber The removed condition's number
	 * @returns {String} The renumbered logic; AND or OR stays as it is
	 */
	_renumberLogic(removedNumber) {
		const logic = this._definition.conditionLogic;
		const renumberCondition = (text) => {
			const number = Number(text);
			return number === removedNumber ? "?" : String(number > removedNumber ? number - 1 : number);
		};
		return this.isCustomLogic ? logic.replace(/\d+/g, renumberCondition) : logic;
	}

	/**
	 * @description Replaces a condition outright, then saves
	 * @param {Number} index The condition's position
	 * @param {Object} condition The new condition
	 */
	_replaceCondition(index, condition) {
		const conditions = [...this._definition.conditions];
		conditions[index] = condition;
		this._updateDefinition({ conditions });
	}

	/**
	 * @description Looks up each condition's field, so its row offers the right operators and values
	 */
	async _resolveFields() {
		const { objectApiName, conditions } = this._definition;
		const paths = conditions.map((condition) => condition.field).filter(Boolean);
		const requests = paths.map((path) => resolveField(objectApiName, path));
		const fields = await Promise.all(requests);
		// Fields of an object the admin has since switched away from would overwrite the new object's fields
		if (objectApiName === this._definition.objectApiName) {
			this._storeFields(paths, fields);
		}
	}

	/**
	 * @description Saves a resource to the condition's slot, keeping its slot if the type is unchanged. Record
	 * collections also type their slot's generic input to their object, which Flow Builder needs to save the flow.
	 * @param {Number} index The condition's position
	 * @param {String} reference The resource
	 * @param {String} objectType A record collection's object
	 */
	_saveSlotValue(index, reference, objectType) {
		const condition = this._definition.conditions[index];
		const target = this._initTarget(this._fieldsByPath[condition.field], condition.operator);
		const typePrefix = SLOT_PREFIXES[target.type] + (target.isCollection ? "Collection" : "");
		const prefix = objectType ? RECORD_SLOT_PREFIX : typePrefix;
		const slot = this._findFreeSlot(prefix, index);
		if (slot) {
			this._fillSlot(index, slot, reference, objectType);
		} else {
			this._flagNoFreeSlot(index);
		}
	}

	/**
	 * @description Saves a resource to a slot, releasing the condition's old slot, and points the condition at it
	 * @param {Number} index The condition's position
	 * @param {String} slot The free slot's name
	 * @param {String} reference The resource
	 * @param {String} objectType A record collection's object
	 */
	_fillSlot(index, slot, reference, objectType) {
		const condition = this._definition.conditions[index];
		if (condition.slot !== slot) {
			this._releaseSlot(condition);
		}
		this._saveInput(slot, reference, REFERENCE);
		this._values = { ...this._values, [slot]: { name: slot, value: reference, valueDataType: REFERENCE } };
		this._replaceCondition(index, { field: condition.field, operator: condition.operator, slot });
		this._setGenericType(`T__${slot}`, objectType);
	}

	/**
	 * @description Flags a condition whose resource has no free slot of its type, dropping its old value
	 * @param {Number} index The condition's position
	 */
	_flagNoFreeSlot(index) {
		const condition = this._definition.conditions[index];
		// Keeping the old value would save it in place of the picked resource, once Done clears the error. The error
		// is saved too, so a reopened editor doesn't read the row as a blank value; Apex ignores it
		const error = `This action takes up to ${SLOT_COUNT} resources of this type.`;
		this._releaseSlot(condition);
		this._replaceCondition(index, { field: condition.field, operator: condition.operator, error });
	}

	/**
	 * @description Writes the definition as JSON, without rows still being filled in
	 * @returns {String} The JSON
	 */
	_serializeDefinition() {
		const { fields, orderBy } = this._definition;
		const definition = {
			...this._definition,
			fields: fields.filter(Boolean),
			orderBy: orderBy.filter((sortOrder) => sortOrder.field)
		};
		return JSON.stringify(definition);
	}

	/**
	 * @description Keeps resolved fields by their paths, beside those resolved before
	 * @param {Array} paths The conditions' field paths
	 * @param {Array} fields Each path's field, in the same order
	 */
	_storeFields(paths, fields) {
		const entries = paths.map((path, index) => [path, fields[index]]);
		const resolvedFieldsByPath = Object.fromEntries(entries);
		this._fieldsByPath = { ...this._fieldsByPath, ...resolvedFieldsByPath };
	}

	/**
	 * @description Types the outputs to the queried object, and the record collection slots too, since Flow Builder
	 * needs every generic input typed before it can save the flow; a slot in use is retyped when it gets its value
	 * @param {String} objectApiName The queried object
	 */
	_setGenericTypes(objectApiName) {
		const typeNames = ["U__record", "U__records", ...RECORD_SLOTS.map((slot) => `T__${slot}`)];
		typeNames.forEach((typeName) => this._setGenericType(typeName, objectApiName));
	}

	/**
	 * @description Shows an input's error in the input itself, or clears it
	 * @param {Element} input An input whose `data-error` names its error
	 */
	_showInputError(input) {
		const message = this._errors[input.dataset.error] ?? "";
		input.setCustomValidity(message);
		input.reportValidity();
	}

	/**
	 * @description Starts the query over for a new object, since the old object's fields don't apply
	 * @param {String} objectApiName The new object, or blank
	 */
	_startQuery(objectApiName) {
		this._releaseAllSlots();
		this._isCustomLogic = false;
		// Like Get Records, a new query filters by all conditions, starting with an empty one
		const conditions = objectApiName ? [NEW_CONDITION] : [];
		// Replaced, not merged, so the old object's logic and options go too
		this._definition = parseDefinition();
		this._updateDefinition({ objectApiName, conditions, conditionLogic: "AND" });
		this._setGenericTypes(objectApiName);
	}

	/**
	 * @description Reads a number input, which blank clears. A fraction stays as typed, so validate flags it
	 * @param {String} value The input's value
	 * @returns {Number} The number, or null
	 */
	_toNumber(value) {
		return value === "" || value == null ? null : Number(value);
	}

	/**
	 * @description Merges changes into the definition, then saves it as JSON, without rows still being filled in
	 * @param {Object} changes The definition's new properties
	 */
	_updateDefinition(changes) {
		this._definition = { ...this._definition, ...changes };
		this._savedJson = this._serializeDefinition();
		this._saveInput("queryDefinition", this._savedJson, "String");
		if (this._hasValidated) {
			this._refreshErrors();
		}
	}

	/**
	 * @description Checks that a condition has a field, an operator, and a value Apex takes; like Get Records, a blank
	 * value checks for a blank field on the operators `BLANK_VALUE_OPERATORS` lists
	 * @param {Object} condition The condition
	 * @param {Number} index The condition's position
	 * @returns {Object} An error, or null
	 */
	_validateCondition(condition, index) {
		const hasValue =
			Boolean(condition.slot) || condition.value != null || condition.values || condition.dateLiteral;
		const isValueOptional = BLANK_VALUE_OPERATORS.includes(condition.operator);
		const isComplete = condition.field && condition.operator && (hasValue || isValueOptional);
		const errorString = condition.error ?? (isComplete ? this._validateValue(condition) : REQUIRED_ERROR);
		return errorString ? { key: `condition-${index}`, errorString } : null;
	}

	/**
	 * @description Checks a typed value: Apex rejects a fraction for a whole-number field
	 * @param {Object} condition A complete condition
	 * @returns {String} An error, or null
	 */
	_validateValue(condition) {
		const fieldType = toValueField(this._fieldsByPath[condition.field], condition.operator)?.type;
		const isWholeNumber = ["INTEGER", "LONG"].includes(fieldType);
		// Checks the text, since a JS number rounds off a fraction Apex's Decimal keeps, ex: 42.0000000000000001
		const isFraction = isWholeNumber && /\.\d*[1-9]/.test(condition.value ?? "");
		return isFraction ? "Enter a whole number." : null;
	}

	/**
	 * @description Checks custom logic: only condition numbers, AND, OR, NOT, and parentheses, well formed, naming each
	 * condition exactly, since a condition the logic leaves out doesn't apply, with AND and OR in separate parentheses
	 * @returns {Object} An error, or null
	 */
	_validateLogic() {
		const logic = this._definition.conditionLogic ?? "";
		const conditionCount = this._definition.conditions.length;
		const isValid = !this.isCustomLogic || isValidLogic(logic, conditionCount);
		return isValid
			? null
			: { key: "conditionLogic", errorString: "Enter valid condition logic, ex: 1 AND (2 OR 3)." };
	}

	/**
	 * @description Checks that a sort has its field, like Get Records
	 * @param {Object} sortOrder The sort field
	 * @param {Number} index The row
	 * @returns {Object} An error, or null
	 */
	_validateSortOrder(sortOrder, index) {
		return sortOrder.field ? null : { key: `sortOrder-${index}`, errorString: REQUIRED_ERROR };
	}

	/**
	 * @description Checks the Rows option: SOQL rejects sort fields with For Update, and Apex rejects an offset
	 * @returns {Object} An error, or null
	 */
	_validateUsage() {
		const isSorted = this._definition.orderBy.some((sortOrder) => sortOrder.field);
		const isSkipped = this._definition.rowOffset != null;
		const isLocked = this._definition.usage === "FOR_UPDATE";
		const errorString = isSorted
			? "SOQL can't sort the records it locks. Remove the sort fields, or pick another Rows option."
			: "SOQL can't skip the records it locks. Remove the offset, or pick another Rows option.";
		return isLocked && (isSorted || isSkipped) ? { key: "usage", errorString } : null;
	}
}
