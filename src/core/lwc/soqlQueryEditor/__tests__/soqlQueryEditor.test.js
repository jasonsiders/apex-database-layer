import { createElement } from "lwc";
import { readFileSync } from "fs";
import path from "path";
import SoqlQueryEditor from "c/soqlQueryEditor";
import getObjects from "@salesforce/apex/InvocableSoql.getObjects";
import getFields from "@salesforce/apex/InvocableSoql.getFields";
import isSystemModeWithoutSharing from "@salesforce/apex/InvocableSoql.isSystemModeWithoutSharing";
import CONTEXT from "../../flowResourceMenu/__tests__/data/context.json";
import FIELDS from "../../soqlFieldMenu/__tests__/data/fields.json";

jest.mock(
	"@salesforce/apex/InvocableSoql.getObjects",
	() => {
		const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
		return { default: createApexTestWireAdapter(jest.fn()) };
	},
	{ virtual: true }
);
jest.mock("@salesforce/apex/InvocableSoql.isSystemModeWithoutSharing", () => ({ default: jest.fn() }), {
	virtual: true
});
jest.mock("@salesforce/apex/InvocableSoql.getFields", () => ({ default: jest.fn() }), { virtual: true });

const OBJECTS = [
	{ apiName: "Contact", label: "Contact" },
	{ apiName: "Account", label: "Account" }
];

async function flush() {
	for (let i = 0; i < 5; i++) {
		// eslint-disable-next-line no-await-in-loop, @lwc/lwc/no-async-operation
		await new Promise((resolve) => setTimeout(resolve, 0));
	}
}

async function render(definition, inputs = []) {
	const element = createElement("c-soql-query-editor", { is: SoqlQueryEditor });
	const saved = definition
		? [{ name: "queryDefinition", value: JSON.stringify(definition), valueDataType: "String" }]
		: [];
	Object.assign(element, {
		elementInfo: { apiName: "Get_Contacts", type: "Action", actionName: "InvocableSoql" },
		inputVariables: [...saved, ...inputs],
		builderContext: CONTEXT.builderContext,
		automaticOutputVariables: CONTEXT.automaticOutputVariables,
		genericTypeMappings: []
	});
	const events = [];
	const listener = (event) => events.push({ type: event.type, detail: event.detail });
	[
		"configuration_editor_input_value_changed",
		"configuration_editor_input_value_deleted",
		"configuration_editor_generic_type_mapping_changed"
	].forEach((type) => element.addEventListener(type, listener));
	document.body.appendChild(element);
	getObjects.emit(OBJECTS);
	await flush();
	return { element, events };
}

function savedDefinition(events) {
	const saves = events.filter(
		(event) => event.type === "configuration_editor_input_value_changed" && event.detail.name === "queryDefinition"
	);
	return JSON.parse(saves.at(-1).detail.newValue);
}

// What choosing an object starts, like Get Records: all conditions, with one to fill in
const NEW_QUERY = {
	conditions: [{ field: null, operator: null }],
	conditionLogic: "AND",
	fields: [],
	orderBy: []
};

function rows(element, name) {
	return [...element.shadowRoot.querySelectorAll(`[data-name="${name}"]`)];
}

function valuePicker(element, index) {
	return rows(element, "condition")[index].querySelector('[data-role="value"]');
}

async function fire(target, detail) {
	target.dispatchEvent(new CustomEvent("change", { detail }));
	await flush();
}

async function pickField(element, index, value) {
	const fieldPath = rows(element, "condition")[index].querySelector("c-soql-field-path");
	const objectApiName = "Contact";
	const field = value.includes(".")
		? FIELDS.Account.find((candidate) => candidate.apiName === value.split(".")[1])
		: FIELDS[objectApiName].find((candidate) => candidate.apiName === value);
	await fire(fieldPath, { value, field });
}

function withCondition(condition) {
	return { objectApiName: "Contact", fields: [], conditions: [condition], orderBy: [] };
}

describe("c-soql-query-editor", () => {
	beforeEach(() => {
		getFields.mockImplementation(({ objectApiName }) => Promise.resolve(FIELDS[objectApiName] ?? []));
	});

	afterEach(() => {
		while (document.body.firstChild) {
			document.body.removeChild(document.body.firstChild);
		}
		jest.clearAllMocks();
	});

	it("offers the objects by label, and only the object picker until one is chosen", async () => {
		const { element } = await render();

		const picker = element.shadowRoot.querySelector('c-flow-resource-picker[data-name="objectApiName"]');
		expect(picker.picklistValues.map((option) => option.value)).toEqual(["Account", "Contact"]);
		expect(element.shadowRoot.querySelectorAll("c-soql-field-path")).toHaveLength(0);
	});

	it("orders sections like SOQL's clauses, collapsing all but the filter, and lets several stay open", async () => {
		const { element } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });

		const accordion = element.shadowRoot.querySelector("lightning-accordion");
		const sections = [...accordion.querySelectorAll("lightning-accordion-section")];
		expect(sections.map((section) => section.label)).toEqual([
			"Select Contact Fields to Store",
			"Filter Contact Records",
			"Sort and Limit Contact Records",
			"Advanced Query Options"
		]);
		expect(accordion.allowMultipleSectionsOpen).toBe(true);
		expect(accordion.activeSectionName).toBe(sections[1].name);
	});

	it("starts the stored fields with a fixed Id row, like Get Records, shown even with no fields", async () => {
		const { element } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });

		const [fields] = element.shadowRoot.querySelectorAll("lightning-accordion-section");
		const idField = fields.querySelector('lightning-input[data-name="idField"]');
		expect(idField.value).toBe("Id");
		expect(idField.disabled).toBe(true);
		expect(fields.querySelector("p")).toBeNull();
	});

	it("keeps a newly picked field's type when the old object's fields load late", async () => {
		let finishLoading;
		getFields.mockImplementationOnce(
			() =>
				new Promise((resolve) => {
					finishLoading = resolve;
				})
		);
		const condition = { field: "Code__c", operator: "EQUALS", value: "A" };
		const { element } = await render({
			objectApiName: "Widget__c",
			conditions: [condition],
			fields: [],
			orderBy: []
		});
		const objectPicker = element.shadowRoot.querySelector('c-flow-resource-picker[data-name="objectApiName"]');
		await fire(objectPicker, { value: "Account", valueDataType: "String" });
		const dateField = { apiName: "Code__c", label: "Code", type: "DATE", isFilterable: true, picklistValues: [] };
		await fire(rows(element, "condition")[0].querySelector("c-soql-field-path"), {
			value: "Code__c",
			field: dateField
		});

		finishLoading([{ ...dateField, type: "STRING" }]);
		await flush();

		// Date operators, not the old object's text ones
		const operator = rows(element, "condition")[0].querySelector('[data-role="operator"]');
		expect(operator.options.map((option) => option.value)).toContain("GREATER_THAN");
	});

	it("shows a saved Id only in the fixed Id row", async () => {
		const { element } = await render({
			objectApiName: "Contact",
			conditions: [],
			fields: ["Id", "LastName"],
			orderBy: []
		});

		const storedFields = rows(element, "field").map((row) => row.querySelector("c-soql-field-path").value);
		expect(storedFields).toEqual(["LastName"]);
	});

	it("leaves out the AND/OR column until a condition needs it", async () => {
		const condition = { field: "LastName", operator: "IS_NULL", value: "true" };
		const query = { objectApiName: "Contact", fields: [], conditionLogic: "AND", orderBy: [] };
		const prefixes = (element) => [
			...element.shadowRoot.querySelectorAll('[data-name="condition"] .editor-row-prefix')
		];

		const { element: single } = await render({ ...query, conditions: [condition] });
		const { element: pair } = await render({ ...query, conditions: [condition, condition] });
		const { element: custom } = await render({ ...query, conditions: [condition], conditionLogic: "1" });

		expect(prefixes(single)).toHaveLength(0);
		expect(prefixes(pair).map((prefix) => prefix.textContent)).toEqual(["", "AND"]);
		expect(prefixes(custom).map((prefix) => prefix.textContent)).toEqual(["1"]);
	});

	it("puts Limit with the sort, and the rarely used Offset in advanced", async () => {
		const { element } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });

		const [, , sort, advanced] = element.shadowRoot.querySelectorAll("lightning-accordion-section");
		const names = (section) => [...section.querySelectorAll(".editor-input")].map((input) => input.dataset.name);
		expect(names(sort)).toEqual(["rowLimit"]);
		expect(names(advanced)).toEqual(["accessLevel", "usage", "rowOffset"]);
		expect(element.shadowRoot.querySelector('[data-name="rowLimit"]').placeholder).toBe("All records");
	});

	it.each([
		[
			"ignores sharing",
			() => Promise.resolve(true),
			"System Mode Without Sharing",
			"System Mode With Sharing is off"
		],
		["applies sharing", () => Promise.resolve(false), "System Mode With Sharing", "System Mode Without Sharing,"],
		["can't be read", () => Promise.reject(new Error("No access")), "System Mode", "decides whether"]
	])("labels System Mode by whether the org's parameter %s, read fresh each time", async (_, read, label, help) => {
		isSystemModeWithoutSharing.mockImplementationOnce(read);
		const { element } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });

		const accessLevel = element.shadowRoot.querySelector('[data-name="accessLevel"]');
		expect(accessLevel.options).toEqual([
			{ label: "User Mode", value: "USER_MODE" },
			{ label, value: "SYSTEM_MODE" }
		]);
		// The help explains the mode the org allows, and how to enable the other
		expect(accessLevel.fieldLevelHelp).toContain(help);
	});

	it("reads the sharing parameter again when Access Level gets focus, so a change made meanwhile shows", async () => {
		isSystemModeWithoutSharing.mockResolvedValueOnce(false);
		const { element } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });
		const accessLevel = element.shadowRoot.querySelector('[data-name="accessLevel"]');
		const systemModeLabel = () => accessLevel.options.find((option) => option.value === "SYSTEM_MODE").label;
		expect(systemModeLabel()).toBe("System Mode With Sharing");

		isSystemModeWithoutSharing.mockResolvedValueOnce(true);
		accessLevel.dispatchEvent(new CustomEvent("focus"));
		await flush();
		expect(systemModeLabel()).toBe("System Mode Without Sharing");
	});

	it("starts Not Sorted with a warning, then asks for a Sort By field, like Get Records", async () => {
		const { element, events } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });
		const sortRows = () => rows(element, "sortOrder");
		const direction = (row) => row.querySelector('[data-property="direction"]');
		const warning = () => element.shadowRoot.querySelector('[data-name="unsortedWarning"]');
		const addSort = () => element.shadowRoot.querySelector('lightning-button[data-name="addSort"]');

		expect(sortRows()).toHaveLength(1);
		expect(direction(sortRows()[0]).value).toBe("NOT_SORTED");
		expect(direction(sortRows()[0]).options.map((option) => option.label)).toEqual([
			"Not Sorted",
			"Ascending",
			"Descending"
		]);
		expect(sortRows()[0].querySelector("c-soql-field-path")).toBeNull();
		expect(warning().textContent).toContain(
			"If you store only the first record, filter by a unique field, such as ID."
		);
		expect(addSort()).toBeNull();
		expect(element.validate()).toEqual([]);

		await fire(direction(sortRows()[0]), { value: "DESCENDING" });
		const sortBy = sortRows()[0].querySelector("c-soql-field-path");
		expect(sortBy.label).toBe("Sort By");
		expect(warning()).toBeNull();
		expect(addSort()).not.toBeNull();
		// Like Get Records, a sort needs its field
		expect(element.validate().map((error) => error.key)).toEqual(["sortOrder-0"]);
		await flush();
		expect(sortRows()[0].querySelector("c-soql-field-path").errorMessage).toBe("Enter a value.");

		await fire(sortBy, { value: "LastName" });
		expect(savedDefinition(events).orderBy).toEqual([{ field: "LastName", direction: "DESCENDING" }]);
		expect(element.validate()).toEqual([]);

		await fire(direction(sortRows()[0]), { value: "NOT_SORTED" });
		expect(savedDefinition(events).orderBy).toEqual([]);
		expect(warning()).not.toBeNull();
	});

	it("adds more sort fields once sorted, each ascending or descending, with blank values last by checkbox", async () => {
		const orderBy = [
			{ field: "LastName", direction: "ASCENDING" },
			{ field: "FirstName", direction: "ASCENDING" }
		];
		const { element, events } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy });
		const blanksLast = (row) => row.querySelector('lightning-input[data-name="blankValuesLast"]');

		const [first, second] = rows(element, "sortOrder");
		expect(blanksLast(first).type).toBe("checkbox");
		expect(blanksLast(first).label).toBe("Blank values last");
		// Like Get Records, an unset null order puts blank values first
		expect(blanksLast(first).checked).toBe(false);
		// The first row's Not Sorted removes the sort, so only later rows show a remove button
		expect(first.querySelector(".editor-row-remove").classList).toContain("slds-hidden");
		expect(second.querySelector(".editor-row-remove").classList).not.toContain("slds-hidden");

		element.shadowRoot.querySelector('lightning-button[data-name="addSort"]').click();
		await flush();
		const added = rows(element, "sortOrder")[2];
		const addedDirection = added.querySelector('[data-property="direction"]');
		expect(addedDirection.value).toBe("ASCENDING");
		expect(addedDirection.options.map((option) => option.value)).toEqual(["ASCENDING", "DESCENDING"]);

		// Each row's checkbox changes only its own sort field
		await fire(blanksLast(second), { checked: true });
		expect(savedDefinition(events).orderBy).toEqual([
			{ field: "LastName", direction: "ASCENDING" },
			{ field: "FirstName", direction: "ASCENDING", nullOrder: "NULLS_LAST" }
		]);
		await fire(blanksLast(second), { checked: false });
		expect(savedDefinition(events).orderBy[1].nullOrder).toBe("NULLS_FIRST");
		expect(savedDefinition(events).orderBy[0].nullOrder).toBeUndefined();
	});

	it("removes a sort field, keeping the others", async () => {
		const { element, events } = await render({ objectApiName: "Contact", conditions: [], fields: [], orderBy: [] });
		const sortRows = () => rows(element, "sortOrder");
		await fire(sortRows()[0].querySelector('[data-property="direction"]'), { value: "DESCENDING" });
		await fire(sortRows()[0].querySelector("c-soql-field-path"), { value: "LastName" });
		element.shadowRoot.querySelector('lightning-button[data-name="addSort"]').click();
		await flush();
		await fire(sortRows()[1].querySelector("c-soql-field-path"), { value: "FirstName" });

		sortRows()[1].querySelector("lightning-button-icon").click();
		await flush();

		expect(savedDefinition(events).orderBy).toEqual([{ field: "LastName", direction: "DESCENDING" }]);
		expect(sortRows()).toHaveLength(1);
	});

	it("starts the query when an object is chosen, typing the outputs and record slots to it", async () => {
		const { element, events } = await render();

		const picker = element.shadowRoot.querySelector('c-flow-resource-picker[data-name="objectApiName"]');
		await fire(picker, { value: "Contact", valueDataType: "String" });

		// Like Get Records, a new query filters by all conditions, starting with an empty one
		expect(savedDefinition(events)).toEqual({ ...NEW_QUERY, objectApiName: "Contact" });
		expect(element.shadowRoot.querySelector('lightning-combobox[data-name="conditionLogic"]').value).toBe("AND");
		expect(rows(element, "condition")).toHaveLength(1);
		const mappings = events.filter((event) => event.type === "configuration_editor_generic_type_mapping_changed");
		expect(mappings.map((event) => event.detail.typeName)).toEqual([
			"U__record",
			"U__records",
			...Array.from({ length: 5 }, (_, index) => `T__recordCollection${index + 1}`)
		]);
		expect(mappings.every((event) => event.detail.typeValue === "Contact")).toBe(true);
	});

	it("starts over when the object changes, releasing slots", async () => {
		// The old object's logic and options go too:
		const definition = {
			...withCondition({ field: "LastName", operator: "EQUALS", slot: "text1" }),
			conditionLogic: "1",
			rowLimit: 5
		};
		const { element, events } = await render(definition, [
			{ name: "text1", value: "textVar", valueDataType: "reference" }
		]);

		const picker = element.shadowRoot.querySelector('c-flow-resource-picker[data-name="objectApiName"]');
		await fire(picker, { value: "Account", valueDataType: "String" });

		expect(events).toContainEqual({ type: "configuration_editor_input_value_deleted", detail: { name: "text1" } });
		expect(savedDefinition(events)).toEqual({ ...NEW_QUERY, objectApiName: "Account" });
	});

	it("starts no condition when the object is cleared, since conditions show only with an object", async () => {
		const { element, events } = await render({ objectApiName: "Contact", fields: [], conditions: [], orderBy: [] });

		const picker = element.shadowRoot.querySelector('c-flow-resource-picker[data-name="objectApiName"]');
		await fire(picker, { value: null, valueDataType: null });

		expect(savedDefinition(events).conditions).toEqual([]);
		expect(element.validate()).toEqual([{ key: "objectApiName", errorString: "Enter a value." }]);
	});

	it("adds a condition, defaulting its operator to the field's first", async () => {
		const { element, events } = await render(withCondition({ field: null, operator: null }));

		await pickField(element, 0, "LastName");

		expect(savedDefinition(events).conditions).toEqual([{ field: "LastName", operator: "EQUALS" }]);
		const operator = rows(element, "condition")[0].querySelector('[data-role="operator"]');
		expect(operator.options.map((option) => option.value)).toEqual([
			"EQUALS",
			"NOT_EQUALS",
			"CONTAINS",
			"STARTS_WITH",
			"ENDS_WITH",
			"LIKE",
			"IN",
			"NOT_IN",
			"IS_NULL"
		]);
	});

	it("saves a resource to the first free slot of its type, and a literal in the definition", async () => {
		const { element, events } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [
				{ field: "LastName", operator: "EQUALS" },
				{ field: "LeadSource", operator: "EQUALS" }
			],
			orderBy: []
		});

		await fire(valuePicker(element, 0), { value: "textVar", valueDataType: "reference" });
		await fire(valuePicker(element, 1), { value: "Account.Name", valueDataType: "reference" });

		expect(events).toContainEqual({
			type: "configuration_editor_input_value_changed",
			detail: { name: "text2", newValue: "Account.Name", newValueDataType: "reference" }
		});
		expect(savedDefinition(events).conditions).toEqual([
			{ field: "LastName", operator: "EQUALS", slot: "text1" },
			{ field: "LeadSource", operator: "EQUALS", slot: "text2" }
		]);
		// Picklist fields offer their values:
		expect(valuePicker(element, 1).picklistValues.map((option) => option.value)).toEqual(["Web", "Phone Inquiry"]);

		await fire(valuePicker(element, 0), { value: "Smith", valueDataType: "String" });

		expect(events).toContainEqual({ type: "configuration_editor_input_value_deleted", detail: { name: "text1" } });
		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "LastName",
			operator: "EQUALS",
			value: "Smith"
		});
	});

	it("saves a record collection for an ID field's IN, typing its slot to the collection's object", async () => {
		const { element, events } = await render(withCondition({ field: "AccountId", operator: "IN" }));

		const picker = valuePicker(element, 0);
		// AccountId holds Account IDs, so only Account collections can match:
		expect(picker).toMatchObject({
			type: "String",
			isCollection: true,
			acceptsRecords: true,
			objectType: "Account"
		});
		await fire(picker, {
			value: "accountsVar",
			valueDataType: "reference",
			objectType: "Account",
			isCollection: true
		});

		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "AccountId",
			operator: "IN",
			slot: "recordCollection1"
		});
		expect(events).toContainEqual({
			type: "configuration_editor_generic_type_mapping_changed",
			detail: { typeName: "T__recordCollection1", typeValue: "Account" }
		});
	});

	it("restricts a parent ID's record collections to the parent's object", async () => {
		const { element } = await render(withCondition({ field: "Account.Id", operator: "IN" }));

		expect(valuePicker(element, 0)).toMatchObject({ acceptsRecords: true, objectType: "Account" });
	});

	it("saves typed collections to collection slots of their type", async () => {
		const { element, events } = await render(withCondition({ field: "Birthdate", operator: "IN" }));

		await fire(valuePicker(element, 0), { value: "datesVar", valueDataType: "reference" });

		expect(savedDefinition(events).conditions[0].slot).toBe("dateCollection1");
	});

	it("saves date literals, boolean constants, and multi-select values in the definition", async () => {
		const { element, events } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [
				{ field: "Birthdate", operator: "EQUALS" },
				{ field: "DoNotCall", operator: "EQUALS" },
				{ field: "Interests__c", operator: "INCLUDES" }
			],
			orderBy: []
		});
		expect(valuePicker(element, 0)).toMatchObject({ type: "Date", allowsDateLiterals: true });
		expect(valuePicker(element, 0).picklistValues[0].value).toBe("TODAY");
		expect(valuePicker(element, 2)).toMatchObject({ isPicklistOnly: true });

		await fire(valuePicker(element, 0), { value: "LAST_N_DAYS:30", valueDataType: "Date" });
		await fire(valuePicker(element, 1), { value: "$GlobalConstant.True", valueDataType: "Boolean" });
		await fire(valuePicker(element, 2), { value: "Golf", valueDataType: "String" });

		expect(savedDefinition(events).conditions).toEqual([
			{ field: "Birthdate", operator: "EQUALS", dateLiteral: "LAST_N_DAYS:30" },
			{ field: "DoNotCall", operator: "EQUALS", value: "true" },
			{ field: "Interests__c", operator: "INCLUDES", values: ["Golf"] }
		]);
	});

	it("clears a value that doesn't suit a new operator, and keeps one that does", async () => {
		const { element, events } = await render(
			withCondition({ field: "LastName", operator: "EQUALS", slot: "text1" }),
			[{ name: "text1", value: "textVar", valueDataType: "reference" }]
		);
		const operator = () => rows(element, "condition")[0].querySelector('[data-role="operator"]');

		await fire(operator(), { value: "CONTAINS" });
		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "LastName",
			operator: "CONTAINS",
			slot: "text1"
		});

		await fire(operator(), { value: "IS_NULL" });
		expect(savedDefinition(events).conditions[0]).toEqual({ field: "LastName", operator: "IS_NULL" });
		expect(events).toContainEqual({ type: "configuration_editor_input_value_deleted", detail: { name: "text1" } });
		expect(valuePicker(element, 0).type).toBe("Boolean");
	});

	it("takes True or False for Is Null, like Get Records", async () => {
		const { element, events } = await render(withCondition({ field: "LastName", operator: "IS_NULL" }));
		expect(element.validate().map((error) => error.key)).toEqual(["condition-0"]);

		await fire(valuePicker(element, 0), { value: "FALSE", valueDataType: "Boolean" });
		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "LastName",
			operator: "IS_NULL",
			value: "false"
		});
		await fire(valuePicker(element, 0), { value: "$GlobalConstant.True", valueDataType: "Boolean" });
		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "LastName",
			operator: "IS_NULL",
			value: "true"
		});
		expect(element.validate()).toEqual([]);
		await fire(valuePicker(element, 0), { value: "booleanVar", valueDataType: "reference" });
		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "LastName",
			operator: "IS_NULL",
			slot: "boolean1"
		});
	});

	it("resets a condition's operator and value when its field changes", async () => {
		const { element, events } = await render(withCondition({ field: "LastName", operator: "EQUALS", value: "x" }));

		await pickField(element, 0, "Account.AnnualRevenue");

		expect(savedDefinition(events).conditions[0]).toEqual({ field: "Account.AnnualRevenue", operator: "EQUALS" });
		expect(valuePicker(element, 0).type).toBe("Number");
	});

	it("flags a condition when every slot of its type is taken", async () => {
		const conditions = Array.from({ length: 6 }, (_, index) => ({
			field: "LastName",
			operator: "EQUALS",
			...(index < 5 ? { slot: `text${index + 1}` } : { value: "Old" })
		}));
		const { element, events } = await render({ objectApiName: "Contact", fields: [], conditions, orderBy: [] });
		// After Done, errors track each change; the slot error must win over the emptied row's
		expect(element.validate()).toEqual([]);

		await fire(valuePicker(element, 5), { value: "textVar", valueDataType: "reference" });

		const savedSlots = events.filter((event) => event.detail?.name?.startsWith("text"));
		expect(savedSlots).toEqual([]);
		expect(rows(element, "condition")[5].textContent).toContain("up to 5 resources");
		expect(rows(element, "condition")[5].textContent).not.toContain("Enter a value.");
		// The old value is dropped rather than saved in place of the picked resource, and the error is saved, so a
		// reopened editor still flags the row instead of reading it as a blank value:
		const tooManyError = "This action takes up to 5 resources of this type.";
		expect(savedDefinition(events).conditions[5]).toEqual({
			field: "LastName",
			operator: "EQUALS",
			error: tooManyError
		});
		expect(element.validate()).toEqual([{ key: "condition-5", errorString: tooManyError }]);
		const reopened = await render(withCondition(savedDefinition(events).conditions[5]));
		expect(reopened.element.validate()).toEqual([{ key: "condition-0", errorString: tooManyError }]);
		// The error moves with its row through later edits:
		rows(element, "condition")[0].querySelector("lightning-button-icon").click();
		await flush();
		expect(rows(element, "condition")[4].textContent).toContain("up to 5 resources");
		expect(savedDefinition(events).conditions[4]).toEqual({
			field: "LastName",
			operator: "EQUALS",
			error: tooManyError
		});
	});

	it("removes a condition and its slot", async () => {
		const { element, events } = await render(
			withCondition({ field: "LastName", operator: "EQUALS", slot: "text1" })
		);

		rows(element, "condition")[0].querySelector("lightning-button-icon").click();
		await flush();

		expect(events).toContainEqual({ type: "configuration_editor_input_value_deleted", detail: { name: "text1" } });
		expect(savedDefinition(events).conditions).toEqual([]);
	});

	it("shows a saved slot's resource, and keeps unfinished rows when Flow Builder echoes the definition", async () => {
		const definition = withCondition({ field: "LastName", operator: "EQUALS", slot: "text1" });
		const slotInput = { name: "text1", value: "textVar", valueDataType: "reference" };
		const { element, events } = await render(definition, [slotInput]);
		expect(valuePicker(element, 0)).toMatchObject({ value: "textVar", valueDataType: "reference" });

		element.shadowRoot.querySelector('lightning-button[data-name="addCondition"]').click();
		await flush();
		const echoed = { name: "queryDefinition", value: events.at(-1).detail.newValue, valueDataType: "String" };
		element.inputVariables = [echoed, slotInput];
		await flush();

		expect(rows(element, "condition")).toHaveLength(2);
	});

	it("offers None to get every record, like Get Records, and starts a condition when filtering again", async () => {
		const { element, events } = await render(
			withCondition({ field: "LastName", operator: "EQUALS", slot: "text1" })
		);
		const logic = element.shadowRoot.querySelector('lightning-combobox[data-name="conditionLogic"]');
		const addCondition = () => element.shadowRoot.querySelector('lightning-button[data-name="addCondition"]');
		expect(logic.options[0]).toEqual({ label: "None—Get All Contact Records", value: "NONE" });
		expect(logic.value).toBe("AND");

		await fire(logic, { value: "NONE" });
		expect(events).toContainEqual({ type: "configuration_editor_input_value_deleted", detail: { name: "text1" } });
		expect(savedDefinition(events)).toMatchObject({ conditions: [], conditionLogic: "AND" });
		expect(logic.value).toBe("NONE");
		expect(addCondition()).toBeNull();
		expect(element.validate()).toEqual([]);

		await fire(logic, { value: "OR" });
		expect(savedDefinition(events)).toMatchObject({
			conditions: [{ field: null, operator: null }],
			conditionLogic: "OR"
		});
		expect(addCondition()).not.toBeNull();
	});

	it("starts custom logic from None with one condition", async () => {
		const { element, events } = await render(withCondition({ field: null, operator: null }));
		const logic = element.shadowRoot.querySelector('lightning-combobox[data-name="conditionLogic"]');
		await fire(logic, { value: "NONE" });

		await fire(logic, { value: "CUSTOM" });

		expect(savedDefinition(events)).toMatchObject({
			conditions: [{ field: null, operator: null }],
			conditionLogic: "1"
		});
	});

	it("switches to custom logic, starting from AND of every condition, and validates it", async () => {
		const { element, events } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [
				{ field: "LastName", operator: "IS_NULL", value: "true" },
				{ field: "LeadSource", operator: "IS_NULL", value: "true" }
			],
			orderBy: []
		});
		const logic = element.shadowRoot.querySelector('lightning-combobox[data-name="conditionLogic"]');

		await fire(logic, { value: "CUSTOM" });
		expect(savedDefinition(events).conditionLogic).toBe("1 AND 2");
		expect(element.validate()).toEqual([]);

		const custom = element.shadowRoot.querySelector('lightning-input[data-name="customLogic"]');
		await fire(custom, { value: "1 OR 3" });
		expect(element.validate()).toEqual([{ key: "conditionLogic", errorString: expect.any(String) }]);
		await fire(custom, { value: "1; DELETE" });
		expect(element.validate()).toHaveLength(1);

		await fire(logic, { value: "OR" });
		expect(savedDefinition(events).conditionLogic).toBe("OR");
	});

	it("joins conditions with AND or OR, numbers them for custom logic, and disables an operator until its field is picked and a value until its operator is, like Get Records", async () => {
		const conditions = [
			{ field: "LastName", operator: "IS_NULL" },
			{ field: null, operator: null }
		];
		const { element } = await render({ objectApiName: "Contact", fields: [], conditions, orderBy: [] });
		const prefixes = () =>
			rows(element, "condition").map((row) => row.querySelector(".editor-row-prefix").textContent.trim());
		const logic = element.shadowRoot.querySelector('lightning-combobox[data-name="conditionLogic"]');

		expect(prefixes()).toEqual(["", "AND"]);
		const operators = rows(element, "condition").map((row) => row.querySelector('[data-role="operator"]'));
		expect(operators.map((operator) => operator.disabled)).toEqual([false, true]);
		// Like Get Records, the disabled operator reads Equals
		expect(operators[1].placeholder).toBe("Equals");
		expect([valuePicker(element, 0).disabled, valuePicker(element, 1).disabled]).toEqual([false, true]);
		await fire(logic, { value: "OR" });
		expect(prefixes()).toEqual(["", "OR"]);
		await fire(logic, { value: "CUSTOM" });
		expect(prefixes()).toEqual(["1", "2"]);
	});

	it("leaves custom logic for the user to extend as conditions are added, and renumbers it as they're removed", async () => {
		const { element, events } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [
				{ field: "LastName", operator: "IS_NULL", value: "true" },
				{ field: "LeadSource", operator: "IS_NULL", value: "true" },
				{ field: "Birthdate", operator: "IS_NULL", value: "true" }
			],
			conditionLogic: "1 OR (2 AND 3)",
			orderBy: []
		});

		element.shadowRoot.querySelector('lightning-button[data-name="addCondition"]').click();
		await flush();
		// Like Get Records, the logic stays as typed; validation flags that it doesn't name condition 4
		expect(savedDefinition(events).conditionLogic).toBe("1 OR (2 AND 3)");
		expect(element.validate().map((error) => error.key)).toEqual(["condition-3", "conditionLogic"]);

		rows(element, "condition")[0].querySelector("lightning-button-icon").click();
		await flush();
		// The removed condition's number can't be guessed, so it's flagged for the user to fix:
		expect(savedDefinition(events).conditionLogic).toBe("? OR (1 AND 2)");
		// The added condition is still empty, so it's flagged too:
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);

		const custom = element.shadowRoot.querySelector('lightning-input[data-name="customLogic"]');
		await fire(custom, { value: "1 AND 2" });
		// Condition 3 isn't named, so it wouldn't apply:
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);
		await fire(custom, { value: "1 OR 2 AND 3" });
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);
		// SOQL rejects unbalanced parentheses, and conditions or operators out of turn:
		await fire(custom, { value: "1 AND (2 OR 3" });
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);
		await fire(custom, { value: "1 2 OR 3" });
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);
		await fire(custom, { value: "(1 OR 2) AND 3 NOT" });
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2", "conditionLogic"]);
		await fire(custom, { value: "1 OR (2 AND NOT 3)" });
		expect(element.validate().map((error) => error.key)).toEqual(["condition-2"]);
	});

	it("saves typed booleans in lowercase, which Apex reads", async () => {
		const { element, events } = await render(withCondition({ field: "DoNotCall", operator: "EQUALS" }));

		await fire(valuePicker(element, 0), { value: "TRUE", valueDataType: "Boolean" });

		expect(savedDefinition(events).conditions[0]).toEqual({
			field: "DoNotCall",
			operator: "EQUALS",
			value: "true"
		});
	});

	it.each(["constructor", "toString", "valueOf", "__proto__"])(
		"saves typed text that names an Object property: %s",
		async (value) => {
			const { element, events } = await render(withCondition({ field: "LastName", operator: "EQUALS" }));

			await fire(valuePicker(element, 0), { value, valueDataType: "String" });

			expect(savedDefinition(events).conditions[0]).toEqual({ field: "LastName", operator: "EQUALS", value });
		}
	);

	it("flags a missing object, and incomplete conditions", async () => {
		const { element } = await render();
		expect(element.validate()).toEqual([{ key: "objectApiName", errorString: "Enter a value." }]);

		const withIncomplete = await render(withCondition({ field: null, operator: null }));
		expect(withIncomplete.element.validate()).toEqual([{ key: "condition-0", errorString: "Enter a value." }]);
	});

	it("takes a blank value for Equals and Does Not Equal, like Get Records, but not where it would match other records", async () => {
		const blankEquals = await render(withCondition({ field: "LastName", operator: "EQUALS" }));
		expect(blankEquals.element.validate()).toEqual([]);
		const blankNotEquals = await render(withCondition({ field: "LastName", operator: "NOT_EQUALS" }));
		expect(blankNotEquals.element.validate()).toEqual([]);

		// LIKE null matches only blank fields, where Get Records matches every record:
		const blankContains = await render(withCondition({ field: "LastName", operator: "CONTAINS" }));
		expect(blankContains.element.validate()).toEqual([{ key: "condition-0", errorString: "Enter a value." }]);
	});

	it("saves sort fields and fields to store, without unfinished rows", async () => {
		const { element, events } = await render(
			withCondition({ field: "LastName", operator: "IS_NULL", value: "true" })
		);

		await fire(rows(element, "sortOrder")[0].querySelector('[data-property="direction"]'), { value: "DESCENDING" });
		element.shadowRoot.querySelector('lightning-button[data-name="addField"]').click();
		await flush();
		expect(savedDefinition(events)).toMatchObject({ fields: [], orderBy: [] });

		const sortRow = rows(element, "sortOrder")[0];
		await fire(sortRow.querySelector("c-soql-field-path"), { value: "Account.Name" });
		await fire(rows(element, "field")[0].querySelector("c-soql-field-path"), { value: "Account.Owner.Name" });

		expect(savedDefinition(events)).toMatchObject({
			fields: ["Account.Owner.Name"],
			orderBy: [{ field: "Account.Name", direction: "DESCENDING" }]
		});

		await fire(rows(element, "sortOrder")[0].querySelector('[data-property="direction"]'), { value: "NOT_SORTED" });
		rows(element, "field")[0].querySelector("lightning-button-icon").click();
		await flush();
		expect(savedDefinition(events)).toMatchObject({ fields: [], orderBy: [] });
	});

	it("drops stored fields that All Fields covers, then offers only the parents' fields there", async () => {
		const fields = ["LastName", "Account.Name", "Account.Owner.Name"];
		const { element, events } = await render({ objectApiName: "Contact", fields, conditions: [], orderBy: [] });
		const fieldPaths = () => rows(element, "field").map((row) => row.querySelector("c-soql-field-path"));
		const addField = async () => {
			element.shadowRoot.querySelector('lightning-button[data-name="addField"]').click();
			await flush();
		};

		await addField();
		await fire(fieldPaths().at(-1), { value: "*", field: null });
		expect(savedDefinition(events).fields).toEqual(["Account.Name", "Account.Owner.Name", "*"]);

		await addField();
		await fire(fieldPaths().at(-1), { value: "Account.*", field: null });
		expect(savedDefinition(events).fields).toEqual(["Account.Owner.Name", "*", "Account.*"]);
		// Each picker hides the fields other rows already store, keeping its own value pickable:
		// Each picker also hides Id, which the fixed Id row stores
		expect(fieldPaths().map((fieldPath) => fieldPath.storedFields)).toEqual([
			["Id", "*", "Account.*"],
			["Id", "Account.Owner.Name", "Account.*"],
			["Id", "Account.Owner.Name", "*"]
		]);
	});

	it("saves the query options and access level", async () => {
		const { element, events } = await render(
			withCondition({ field: "LastName", operator: "IS_NULL", value: "true" })
		);
		const input = (name) => element.shadowRoot.querySelector(`[data-name="${name}"]`);

		await fire(input("rowLimit"), { value: "10" });
		await fire(input("rowOffset"), { value: "5" });
		await fire(input("usage"), { value: "FOR_UPDATE" });
		await fire(input("accessLevel"), { value: "SYSTEM_MODE" });
		expect(savedDefinition(events)).toMatchObject({ rowLimit: 10, rowOffset: 5, usage: "FOR_UPDATE" });
		expect(events).toContainEqual({
			type: "configuration_editor_input_value_changed",
			detail: { name: "accessLevel", newValue: "SYSTEM_MODE", newValueDataType: "String" }
		});

		await fire(input("rowLimit"), { value: "" });
		await fire(input("usage"), { value: "" });
		expect(savedDefinition(events)).toMatchObject({ rowLimit: null, usage: null });
	});

	it("flags sort fields with For Update, since SOQL can't sort the records it locks", async () => {
		const sortOrder = { field: "LastName", direction: "ASCENDING", nullOrder: "NULLS_FIRST" };
		const { element } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [],
			orderBy: [sortOrder],
			usage: "FOR_UPDATE"
		});

		const usage = element.shadowRoot.querySelector('[data-name="usage"]');
		usage.setCustomValidity = jest.fn();
		expect(element.validate().map((error) => error.key)).toEqual(["usage"]);
		await flush();
		expect(usage.setCustomValidity).toHaveBeenLastCalledWith(
			expect.stringContaining("can't sort the records it locks")
		);
	});

	it("flags an offset with For Update, since SOQL can't skip the records it locks", async () => {
		const { element } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [],
			orderBy: [],
			rowOffset: 0,
			usage: "FOR_UPDATE"
		});

		const usage = element.shadowRoot.querySelector('[data-name="usage"]');
		usage.setCustomValidity = jest.fn();
		expect(element.validate().map((error) => error.key)).toEqual(["usage"]);
		await flush();
		expect(usage.setCustomValidity).toHaveBeenLastCalledWith(
			expect.stringContaining("can't skip the records it locks")
		);
	});

	it("flags a fraction for a whole-number field, which Apex rejects on every run", async () => {
		const { element } = await render({
			objectApiName: "Account",
			fields: [],
			conditions: [
				{ field: "NumberOfEmployees", operator: "LESS_THAN", value: "42.5" },
				{ field: "NumberOfEmployees", operator: "GREATER_THAN", value: "10.0" },
				// Too precise for a JS number, which would round it to 42; Apex's Decimal keeps the fraction
				{ field: "NumberOfEmployees", operator: "NOT_EQUALS", value: "42.0000000000000001" }
			],
			orderBy: []
		});

		expect(element.validate()).toEqual([
			{ key: "condition-0", errorString: "Enter a whole number." },
			{ key: "condition-2", errorString: "Enter a whole number." }
		]);
	});

	it("flags a limit or offset outside its input's bounds, which Flow Builder would otherwise save", async () => {
		const { element } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [],
			orderBy: [],
			rowLimit: 0,
			rowOffset: 2001
		});

		const offset = element.shadowRoot.querySelector('[data-name="rowOffset"]');
		offset.setCustomValidity = jest.fn();
		expect(element.validate().map((error) => error.key)).toEqual(["rowLimit", "rowOffset"]);
		await flush();
		expect(offset.setCustomValidity).toHaveBeenLastCalledWith(expect.stringContaining("from 0 to 2,000"));
		await fire(element.shadowRoot.querySelector('[data-name="rowLimit"]'), { value: "50000" });
		await fire(element.shadowRoot.querySelector('[data-name="rowOffset"]'), { value: "2000" });
		expect(element.validate()).toEqual([]);
	});

	it("flags a fractional limit instead of truncating it, and reads scientific notation in full", async () => {
		const { element, events } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [],
			orderBy: []
		});

		await fire(element.shadowRoot.querySelector('[data-name="rowLimit"]'), { value: "1.9" });
		await fire(element.shadowRoot.querySelector('[data-name="rowOffset"]'), { value: "1e3" });

		expect(savedDefinition(events)).toMatchObject({ rowLimit: 1.9, rowOffset: 1000 });
		expect(element.validate().map((error) => error.key)).toEqual(["rowLimit"]);
	});

	it("rejects a long run of digits in custom logic without stalling the browser", async () => {
		const { element } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [{ field: "LastName", operator: "IS_NULL", value: "true" }],
			conditionLogic: `1 AND ${"1".repeat(30)}x`,
			orderBy: []
		});

		const start = Date.now();
		expect(element.validate().map((error) => error.key)).toEqual(["conditionLogic"]);
		expect(Date.now() - start).toBeLessThan(1000);
	});

	it("clears errors as they're fixed once Done flags them, keeping each on its row", async () => {
		const { element } = await render({
			objectApiName: "Contact",
			fields: [],
			conditions: [
				{ field: "LastName", operator: "EQUALS", value: "x" },
				{ field: null, operator: null }
			],
			conditionLogic: "1 AND (2",
			orderBy: [{ field: "LastName", direction: "ASCENDING", nullOrder: "NULLS_FIRST" }],
			usage: "FOR_UPDATE"
		});
		expect(element.validate().map((error) => error.key)).toEqual(["condition-1", "conditionLogic", "usage"]);
		await flush();

		await fire(element.shadowRoot.querySelector('lightning-combobox[data-name="usage"]'), { value: "ALL_ROWS" });
		expect(element.shadowRoot.textContent).not.toContain("can't sort the records it locks");
		await fire(element.shadowRoot.querySelector('lightning-input[data-name="customLogic"]'), { value: "1 AND 2" });
		expect(element.shadowRoot.textContent).not.toContain("Enter valid condition logic");
		rows(element, "condition")[0].querySelector("lightning-button-icon").click();
		await flush();
		expect(rows(element, "condition")[0].textContent).toContain("Enter a value.");
	});

	it("only assigns slots that InvocableSoql.Input declares", () => {
		// Every slot type the editor can assign: one per value type, plus collections for the kinds that offer IN
		const prefixes = ["text", "number", "date", "dateTime", "time", "boolean"].concat(
			["text", "number", "date", "dateTime", "record"].map((prefix) => `${prefix}Collection`)
		);
		const source = readFileSync(path.resolve(__dirname, "../../../classes/InvocableSoql.cls"), "utf8");
		const declared = new Set([...source.matchAll(/public [\w<>]+ (\w+\d+);/g)].map((match) => match[1]));

		const expected = prefixes.flatMap((prefix) => Array.from({ length: 5 }, (_, index) => `${prefix}${index + 1}`));
		expect(expected.filter((name) => !declared.has(name))).toEqual([]);
		expect(declared.size).toBe(expected.length);
	});

	it("starts over from a definition that isn't valid JSON", async () => {
		const element = createElement("c-soql-query-editor", { is: SoqlQueryEditor });
		element.inputVariables = [{ name: "queryDefinition", value: "{not json", valueDataType: "String" }];
		document.body.appendChild(element);
		await flush();

		expect(element.validate()).toEqual([{ key: "objectApiName", errorString: "Enter a value." }]);
	});
});
