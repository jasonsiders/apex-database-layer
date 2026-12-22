import { createElement } from "lwc";
import FlowResourcePicker from "c/flowResourcePicker";
import CONTEXT from "../../flowResourceMenu/__tests__/data/context.json";
import ACCOUNT from "../../flowResourceMenu/__tests__/data/accountDescribe.json";
import USER from "../../flowResourceMenu/__tests__/data/userDescribe.json";

const mockDescribe = jest.fn();

// Answers each picker separately, like Lightning Data Service, with mockDescribe's result for each object
jest.mock("lightning/uiObjectInfoApi", () => ({
	getObjectInfos: class {
		constructor(dataCallback) {
			this.dataCallback = dataCallback;
		}

		connect() {}

		disconnect() {}

		update({ objectApiNames }) {
			const requests = (objectApiNames ?? []).map((objectApiName) =>
				mockDescribe(objectApiName).then(
					(result) => ({ statusCode: 200, result }),
					() => ({ statusCode: 404, result: [{ errorCode: "NOT_FOUND" }] })
				)
			);
			Promise.all(requests).then((results) => this.dataCallback({ data: { results } }));
		}
	}
}));

const DESCRIBES = { Account: ACCOUNT, User: USER };

async function flush() {
	for (let i = 0; i < 5; i++) {
		// eslint-disable-next-line no-await-in-loop, @lwc/lwc/no-async-operation
		await new Promise((resolve) => setTimeout(resolve, 0));
	}
}

async function render(props = {}) {
	const element = createElement("c-flow-resource-picker", { is: FlowResourcePicker });
	Object.assign(element, {
		name: "accessLevel",
		label: "Access Level",
		builderContext: CONTEXT.builderContext,
		automaticOutputVariables: CONTEXT.automaticOutputVariables,
		...props
	});
	const onChange = jest.fn();
	element.addEventListener("change", onChange);
	document.body.appendChild(element);
	await flush();
	return { element, onChange };
}

function input(element) {
	return element.shadowRoot.querySelector('input[role="combobox"]');
}

function options(element) {
	return [...element.shadowRoot.querySelectorAll('[role="option"]')];
}

function optionLabels(element) {
	return options(element).map((candidate) => candidate.dataset.label);
}

function sectionLabels(element) {
	return [...element.shadowRoot.querySelectorAll(".slds-listbox__option-header")].map((header) => header.textContent);
}

function pillLabel(element) {
	return element.shadowRoot.querySelector(".slds-pill__label")?.textContent;
}

function option(element, label) {
	return options(element).find((candidate) => candidate.dataset.label === label);
}

async function type(element, text) {
	const field = input(element);
	field.value = text;
	field.dispatchEvent(new CustomEvent("input"));
	await flush();
}

async function open(element) {
	input(element).dispatchEvent(new CustomEvent("focus"));
	await flush();
}

async function blur(element) {
	element.shadowRoot
		.querySelector(".slds-combobox")
		.dispatchEvent(new FocusEvent("focusout", { relatedTarget: null }));
	await flush();
}

// In the browser, clicking the link focuses it, and swapping the pill for the input then blurs it
async function editPill(element) {
	const edit = element.shadowRoot.querySelector(".picker-pill-edit");
	edit.click();
	edit.dispatchEvent(new FocusEvent("focusout", { bubbles: true, relatedTarget: null }));
	await flush();
}

async function press(element, key) {
	input(element).dispatchEvent(new KeyboardEvent("keydown", { key }));
	await flush();
}

function lastChange(onChange) {
	return onChange.mock.calls.at(-1)[0].detail;
}

describe("c-flow-resource-picker", () => {
	beforeEach(() => {
		mockDescribe.mockImplementation((objectApiName) => Promise.resolve(DESCRIBES[objectApiName]));
	});

	afterEach(() => {
		while (document.body.firstChild) {
			document.body.removeChild(document.body.firstChild);
		}
		jest.clearAllMocks();
	});

	it("renders a labeled, closed combobox", async () => {
		const { element } = await render({ required: true, helpText: "Pick one" });

		expect(element.shadowRoot.querySelector("label").textContent).toContain("Access Level");
		expect(element.shadowRoot.querySelector("abbr.slds-required")).not.toBeNull();
		expect(element.shadowRoot.querySelector("lightning-helptext").content).toBe("Pick one");
		expect(input(element).placeholder).toBe("Enter value or search resources...");
		expect(input(element).getAttribute("aria-expanded")).toBe("false");
		expect(options(element)).toHaveLength(0);
	});

	it("disables the input", async () => {
		const { element } = await render({ disabled: true });

		expect(input(element).disabled).toBe(true);
	});

	it("keeps a disabled input's value", async () => {
		const { element, onChange } = await render();
		await open(element);
		await type(element, "{!textVar}");
		await blur(element);
		onChange.mockClear();
		element.disabled = true;
		await flush();

		element.shadowRoot.querySelector(".picker-pill-edit").click();
		await flush();

		expect(element.shadowRoot.querySelector(".picker-pill-remove").disabled).toBe(true);
		expect(onChange).not.toHaveBeenCalled();
		expect(element.shadowRoot.querySelector(".picker-pill")).not.toBeNull();
	});

	it("lists the flow's resources when focused", async () => {
		const { element } = await render();

		await open(element);

		expect(input(element).getAttribute("aria-expanded")).toBe("true");
		expect(element.shadowRoot.querySelector(".picker-header").textContent).toBe("All Resources");
		expect(sectionLabels(element)).toContain("Simple Variables");
		expect(optionLabels(element)).toContain("textVar");
		expect(optionLabels(element)).toContain("Current Item from Loop Loop Accounts");
	});

	it("labels Get Records outputs with the object's plural label", async () => {
		const { element } = await render({ type: "SObject", isCollection: true });

		await open(element);

		expect(optionLabels(element)).toContain("Accounts from Get Accounts");
	});

	it("filters resources as the user types", async () => {
		const { element } = await render();
		await open(element);

		await type(element, "text");

		expect(optionLabels(element)).toEqual(["constText", "textVar", "tmplText"]);
	});

	it("shows an empty state when nothing matches", async () => {
		const { element } = await render();
		await open(element);

		await type(element, "zzz");

		expect(options(element)).toHaveLength(0);
		expect(element.shadowRoot.querySelector(".picker-empty").textContent).toContain(
			"couldn't find any matching resources"
		);
	});

	it("selects a resource as a reference, and shows it as a pill", async () => {
		const { element, onChange } = await render();
		await open(element);

		option(element, "textVar").click();
		await flush();

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "textVar", valueDataType: "reference" });
		expect(pillLabel(element)).toBe("textVar");
		expect(options(element)).toHaveLength(0);
	});

	it("takes records of either shape when isCollection is unset, and reports the chosen shape", async () => {
		const { element, onChange } = await render({ name: "record", type: "SObject" });
		await open(element);

		expect(sectionLabels(element)).toEqual(expect.arrayContaining(["Record Collections", "Record Variables"]));
		option(element, "accountsVar").click();
		await flush();

		expect(lastChange(onChange)).toEqual({
			name: "record",
			value: "accountsVar",
			valueDataType: "reference",
			objectType: "Account",
			isCollection: true
		});
	});

	it("lists only its picklist values in picklist-only mode, with a hidden label, like Flow Builder's field pickers", async () => {
		const picklistValues = [
			{ label: "Erp_Id__c", value: "Erp_Id__c", description: "ERP ID", icon: "utility:text" },
			{ label: "Legacy_Id__c", value: "Legacy_Id__c", description: "Legacy ID", icon: "utility:text" }
		];
		const { element, onChange } = await render({
			label: "External ID",
			variant: "label-hidden",
			isPicklistOnly: true,
			picklistValues
		});
		expect(element.shadowRoot.querySelector("label .slds-assistive-text").textContent).toBe("External ID");

		await open(element);

		expect(element.shadowRoot.querySelector(".picker-header")).toBeNull();
		expect(sectionLabels(element)).toEqual([]);
		expect(optionLabels(element)).toEqual(["Erp_Id__c", "Legacy_Id__c"]);
		expect(options(element).map((candidate) => candidate.getAttribute("aria-selected"))).toEqual(["true", "false"]);
		expect(element.shadowRoot.querySelector(".slds-listbox__option-meta").textContent).toBe("ERP ID");
		option(element, "Legacy_Id__c").click();
		await flush();
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "Legacy_Id__c", valueDataType: "String" });
	});

	it("highlights the current value in picklist-only mode, so Enter on open keeps it", async () => {
		const picklistValues = [
			{ label: "Account Contact Role", value: "AccountContactRole" },
			{ label: "Contact", value: "Contact" }
		];
		const props = { isPicklistOnly: true, picklistValues, value: "Contact", valueDataType: "String" };
		const { element, onChange } = await render(props);

		await open(element);
		expect(optionLabels(element)).toEqual(["Account Contact Role", "Contact"]);
		expect(options(element).map((candidate) => candidate.getAttribute("aria-selected"))).toEqual(["false", "true"]);
		await press(element, "Enter");
		// ArrowDown opens a closed menu on the same highlight
		await press(element, "ArrowDown");
		expect(options(element).map((candidate) => candidate.getAttribute("aria-selected"))).toEqual(["false", "true"]);
		await press(element, "Enter");

		expect(onChange).not.toHaveBeenCalled();
	});

	it("saves the typed option on Enter in picklist-only mode, not the first option that contains it", async () => {
		const picklistValues = [
			{ label: "Account Contact Role", value: "AccountContactRole" },
			{ label: "Contact", value: "Contact" }
		];
		const { element, onChange } = await render({ isPicklistOnly: true, picklistValues });
		await open(element);

		await type(element, "contact");
		await press(element, "Enter");

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "Contact", valueDataType: "String" });
	});

	it("lists only the first 200 matches, with a note that typing narrows them", async () => {
		const picklistValues = Array.from({ length: 1532 }, (_, index) => ({
			label: `Object ${index}`,
			value: `Object${index}`
		}));
		const { element } = await render({ isPicklistOnly: true, picklistValues });
		const note = () => element.shadowRoot.querySelector(".picker-truncated")?.textContent;
		const active = () => element.shadowRoot.querySelector('[role="option"][aria-selected="true"]');

		await open(element);
		expect(options(element).length).toBe(200);
		expect(note()).toBe("Showing 200 of 1,532. Type to narrow.");
		// Up from the first option wraps to the last one listed, past the note
		await press(element, "ArrowUp");
		expect(active().dataset.label).toBe("Object 199");

		await type(element, "Object 15");
		expect(options(element).length).toBe(43);
		expect(note()).toBeUndefined();
	});

	it("reopens its menu on a click after Escape closes it, with focus still in the input", async () => {
		const { element } = await render();
		await open(element);
		await press(element, "Escape");
		expect(input(element).getAttribute("aria-expanded")).toBe("false");

		input(element).click();
		await flush();

		expect(input(element).getAttribute("aria-expanded")).toBe("true");
	});

	it("stays closed in picklist-only mode when there's nothing to pick", async () => {
		const { element } = await render({ isPicklistOnly: true, picklistValues: [] });

		await open(element);

		expect(element.shadowRoot.querySelector('[role="listbox"]')).toBeNull();
		expect(input(element).getAttribute("aria-expanded")).toBe("false");
	});

	it("selects a picklist value as a literal", async () => {
		const picklistValues = [{ label: "System Mode", value: "SYSTEM_MODE" }];
		const { element, onChange } = await render({ picklistValues });
		await open(element);

		option(element, "System Mode").click();
		await flush();

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "SYSTEM_MODE", valueDataType: "String" });
		expect(input(element).value).toBe("SYSTEM_MODE");
	});

	it("drills into records and their relationships, with breadcrumbs", async () => {
		const { element, onChange } = await render();
		await open(element);

		option(element, "accountVar").click();
		await flush();

		expect(input(element).value).toBe("{!accountVar.");
		expect(sectionLabels(element)).toEqual(["Relationship Fields", "Record Fields"]);
		const crumbs = [...element.shadowRoot.querySelectorAll("lightning-breadcrumb")].map((crumb) => crumb.label);
		expect(crumbs).toEqual(["All Resources", "accountVar"]);

		option(element, "Owner ID").click();
		await flush();
		expect(input(element).value).toBe("{!accountVar.Owner.");

		option(element, "Email").click();
		await flush();
		expect(lastChange(onChange)).toEqual({
			name: "accessLevel",
			value: "accountVar.Owner.Email",
			valueDataType: "reference"
		});
		expect(pillLabel(element)).toBe("accountVar > Owner ID > Email");
	});

	it("navigates back up through the breadcrumbs", async () => {
		const { element } = await render();
		await open(element);
		option(element, "accountVar").click();
		await flush();

		element.shadowRoot
			.querySelector('lightning-breadcrumb[data-index="-1"]')
			.dispatchEvent(new CustomEvent("click"));
		await flush();

		expect(input(element).value).toBe("");
		expect(element.shadowRoot.querySelector(".picker-header").textContent).toBe("All Resources");
	});

	it("restores the current value when focus leaves mid-drill", async () => {
		const { element, onChange } = await render();
		await open(element);
		option(element, "accountVar").click();
		await flush();
		option(element, "Owner ID").click();
		await flush();
		element.shadowRoot
			.querySelector('lightning-breadcrumb[data-index="0"]')
			.dispatchEvent(new CustomEvent("click"));
		await flush();
		expect(input(element).value).toBe("{!accountVar.");

		await blur(element);

		expect(onChange).not.toHaveBeenCalled();
		expect(input(element).value).toBe("");
	});

	it("drills by typing a merge field path", async () => {
		const { element } = await render();
		await open(element);

		await type(element, "{!accountVar.Own");

		expect(optionLabels(element)).toEqual(["Owner ID", "Owner ID"]);
	});

	it("supports keyboard navigation", async () => {
		const { element, onChange } = await render({ type: "Boolean" });
		await open(element);
		await press(element, "Escape");
		expect(input(element).getAttribute("aria-expanded")).toBe("false");

		await press(element, "ArrowDown");
		await press(element, "ArrowDown");
		await press(element, "ArrowUp");
		const active = element.shadowRoot.querySelector('[role="option"][aria-selected="true"]');
		expect(active.dataset.label).toBe("Current Item from Loop Loop Accounts");
		expect(input(element).getAttribute("aria-activedescendant")).toBe(active.id);

		await type(element, "boolVar");
		await press(element, "ArrowDown");
		await press(element, "Enter");
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "boolVar", valueDataType: "reference" });
	});

	it("highlights the last option on ArrowUp when nothing is highlighted", async () => {
		const { element } = await render({ type: "Boolean" });
		await open(element);

		await press(element, "ArrowUp");

		const active = element.shadowRoot.querySelector('[role="option"][aria-selected="true"]');
		expect(active.id).toBe(options(element).at(-1).id);
	});

	it("highlights from the menu the latest typing loads, not the one it replaces", async () => {
		const { element, onChange } = await render({ type: "Boolean" });
		await open(element);

		input(element).value = "boolVar";
		input(element).dispatchEvent(new CustomEvent("input"));
		input(element).dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowDown" }));
		await flush();
		await press(element, "Enter");

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "boolVar", valueDataType: "reference" });
	});

	it("keeps Escape from closing Flow Builder's editor while the menu is open", async () => {
		const { element } = await render();
		const onKeyDown = jest.fn();
		element.addEventListener("keydown", onKeyDown);
		const escape = () => new KeyboardEvent("keydown", { key: "Escape", bubbles: true, composed: true });
		await open(element);

		input(element).dispatchEvent(escape());
		await flush();
		expect(onKeyDown).not.toHaveBeenCalled();
		expect(input(element).getAttribute("aria-expanded")).toBe("false");

		input(element).dispatchEvent(escape());
		expect(onKeyDown).toHaveBeenCalledTimes(1);
	});

	it("keeps a chosen resource when the input loses focus to its pill", async () => {
		const { element, onChange } = await render();
		await open(element);
		await type(element, "textVar");
		await press(element, "ArrowDown");
		await press(element, "Enter");

		// In the browser, swapping the input for a pill blurs it
		await blur(element);

		expect(onChange).toHaveBeenCalledTimes(1);
		expect(pillLabel(element)).toBe("textVar");
	});

	it("discards an unfinished merge field when focus leaves", async () => {
		const { element, onChange } = await render({ value: "textVar", valueDataType: "reference" });
		await editPill(element);

		await type(element, "{!accountVar.");
		await blur(element);

		expect(onChange).not.toHaveBeenCalled();
		expect(pillLabel(element)).toBe("textVar");
	});

	it("drills when Enter is pressed on a container", async () => {
		const { element } = await render();
		await open(element);
		await type(element, "accountVar");

		await press(element, "ArrowDown");
		await press(element, "Enter");

		expect(input(element).value).toBe("{!accountVar.");
	});

	describe("with host-supplied options", () => {
		const relationshipOption = {
			key: "r:Account",
			value: "Account",
			label: "Account",
			pathLabel: "Account",
			icon: "utility:record_lookup",
			isDrillable: true
		};
		const fieldOption = (value, label, pathLabel) => ({
			key: `f:${value}`,
			value,
			label,
			pathLabel,
			icon: "utility:text",
			isSelectable: true
		});
		const OPTIONS = {
			"": {
				parent: null,
				sections: [
					{ label: "Relationship Fields", items: [relationshipOption] },
					{ label: "Record Fields", items: [fieldOption("LastName", "Last Name", "Last Name")] }
				]
			},
			Account: {
				parent: { value: "Account", pathLabel: "Account" },
				sections: [
					{
						label: "Record Fields",
						items: [fieldOption("Account.Name", "Account Name", "Account > Account Name")]
					}
				]
			}
		};
		const loadOptions = (parentPath) => Promise.resolve(OPTIONS[parentPath] ?? { parent: null, sections: [] });
		const renderWithOptions = () => render({ name: "field", loadOptions, builderContext: undefined });

		it("lists the host's options instead of resources, and drills into them in place", async () => {
			const { element } = await renderWithOptions();
			await open(element);
			expect(optionLabels(element)).toEqual(["Account", "Last Name"]);

			await type(element, "Acc");
			await press(element, "ArrowDown");
			await press(element, "Enter");

			expect(input(element).value).toBe("Account.");
			expect(optionLabels(element)).toEqual(["Account Name"]);
			const crumbs = [...element.shadowRoot.querySelectorAll("lightning-breadcrumb")].map((crumb) => crumb.label);
			expect(crumbs).toEqual(["All Resources", "Account"]);

			element.shadowRoot
				.querySelector('lightning-breadcrumb[data-index="-1"]')
				.dispatchEvent(new CustomEvent("click"));
			await flush();
			expect(input(element).value).toBe("");
		});

		it("selects a lookup row on click, and drills into it from its chevron", async () => {
			const lookupOption = {
				...fieldOption("AccountId", "Account ID", "Account ID"),
				drillValue: "Account",
				isDrillable: true
			};
			const topLevel = { parent: null, sections: [{ label: "Relationship Fields", items: [lookupOption] }] };
			const lookupOptions = (parentPath) => (parentPath ? loadOptions(parentPath) : Promise.resolve(topLevel));
			const { element, onChange } = await render({
				name: "field",
				loadOptions: lookupOptions,
				builderContext: undefined
			});
			await open(element);
			const lookup = () => element.shadowRoot.querySelector('[role="option"][data-label="Account ID"]');

			lookup().querySelector('[data-role="drill"]').click();
			await flush();
			expect(input(element).value).toBe("Account.");
			expect(optionLabels(element)).toEqual(["Account Name"]);

			await type(element, "");
			await press(element, "ArrowDown");
			await press(element, "ArrowRight");
			expect(input(element).value).toBe("Account.");

			await type(element, "");
			lookup().click();
			await flush();
			expect(lastChange(onChange)).toEqual({ name: "field", value: "AccountId", valueDataType: "reference" });
		});

		it("leaves ArrowRight to the text field when no drillable option is highlighted", async () => {
			const { element } = await renderWithOptions();
			await open(element);
			await type(element, "Last");
			const event = new KeyboardEvent("keydown", { key: "ArrowRight", cancelable: true });

			input(element).dispatchEvent(event);

			expect(event.defaultPrevented).toBe(false);
		});

		it("leaves typed text alone when ArrowRight is pressed before its options load", async () => {
			const slowLoadOptions = jest.fn(loadOptions);
			const { element } = await render({
				name: "field",
				loadOptions: slowLoadOptions,
				builderContext: undefined
			});
			await open(element);
			await press(element, "ArrowDown");

			slowLoadOptions.mockImplementationOnce(() => new Promise(() => {}));
			await type(element, "LastName");
			await press(element, "ArrowRight");

			expect(input(element).value).toBe("LastName");
		});

		it("builds breadcrumbs from the host's trail labels, which may contain the separator", async () => {
			const parent = { value: "Broker__r", pathLabel: "Billing > Broker", trailLabels: ["Billing > Broker"] };
			const trailOptions = () => Promise.resolve({ parent, sections: [] });
			const { element } = await render({ name: "field", loadOptions: trailOptions, builderContext: undefined });
			await open(element);
			await type(element, "Broker__r.");

			const crumbs = [...element.shadowRoot.querySelectorAll("lightning-breadcrumb")].map((crumb) => crumb.label);
			expect(crumbs).toEqual(["All Resources", "Billing > Broker"]);
		});

		it("waits for options to load before Enter chooses one", async () => {
			let resolveLoad;
			const slowLoadOptions = jest.fn(loadOptions);
			const { element, onChange } = await render({
				name: "field",
				loadOptions: slowLoadOptions,
				builderContext: undefined
			});
			await open(element);
			await press(element, "ArrowDown");

			slowLoadOptions.mockImplementationOnce(() => new Promise((resolve) => (resolveLoad = resolve)));
			await type(element, "LastName");
			await press(element, "Enter");
			resolveLoad(OPTIONS[""]);
			await flush();

			expect(lastChange(onChange)).toEqual({ name: "field", value: "LastName", valueDataType: "reference" });
			expect(pillLabel(element)).toBe("Last Name");
		});

		it("saves a typed path that names an option, and discards one that doesn't or is unfinished", async () => {
			const { element, onChange } = await renderWithOptions();
			await open(element);

			await type(element, "Account.Name");
			await blur(element);
			expect(lastChange(onChange)).toEqual({ name: "field", value: "Account.Name", valueDataType: "reference" });
			expect(pillLabel(element)).toBe("Account > Account Name");

			await editPill(element);
			expect(input(element).value).toBe("Account.Name");
			await type(element, "Account.Nope");
			await blur(element);
			await editPill(element);
			await type(element, "Account.");
			await blur(element);

			expect(onChange).toHaveBeenCalledTimes(1);
			expect(pillLabel(element)).toBe("Account > Account Name");
		});

		it("keeps a saved path when its pill is edited and left unchanged", async () => {
			const { element, onChange } = await render({
				name: "field",
				value: "Account.Name",
				loadOptions,
				builderContext: undefined
			});

			await editPill(element);
			await blur(element);

			expect(onChange).not.toHaveBeenCalled();
			expect(pillLabel(element)).toBe("Account > Account Name");
		});

		it("shows a saved path as-is when its options fail to load", async () => {
			const failing = () => Promise.reject(new Error("No access"));
			const { element } = await render({
				name: "field",
				value: "Account.Name",
				loadOptions: failing,
				builderContext: undefined
			});

			expect(pillLabel(element)).toBe("Account.Name");
		});

		it("shows a saved path as a pill once its options load", async () => {
			const { element } = await render({ name: "field", value: "Account.Name", builderContext: undefined });

			element.loadOptions = loadOptions;
			await flush();

			expect(pillLabel(element)).toBe("Account > Account Name");
		});
	});

	it("commits typed text when focus leaves", async () => {
		const { element, onChange } = await render();
		await open(element);

		await type(element, "{!textVar}");
		await blur(element);
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "textVar", valueDataType: "reference" });

		element.shadowRoot.querySelector(".picker-pill-remove").click();
		await flush();
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: null, valueDataType: null });

		await type(element, "plain text");
		await press(element, "Enter");
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "plain text", valueDataType: "String" });
	});

	it("saves typed literals of the input's type, and discards text that isn't one", async () => {
		const cases = [
			{ type: "Number", valid: "-42.5", invalid: "forty" },
			{ type: "Date", valid: "2026-11-22", invalid: "11/22/2026" },
			{ type: "Date", valid: "2028-02-29", invalid: "2025-02-29" },
			{ type: "DateTime", valid: "2026-11-22T09:30:00Z", invalid: "2026-11-22" },
			{ type: "DateTime", valid: "2026-11-22T09:30:00-05:30", invalid: "2026-11-22T09:30:00+25:00" },
			{ type: "Time", valid: "09:30:00", invalid: "9am" },
			{ type: "Boolean", valid: "TRUE", invalid: "yes" }
		];
		for (const { type: dataType, valid, invalid } of cases) {
			// eslint-disable-next-line no-await-in-loop
			const { element, onChange } = await render({ type: dataType });
			// eslint-disable-next-line no-await-in-loop
			await type(element, invalid);
			// eslint-disable-next-line no-await-in-loop
			await blur(element);
			expect(onChange).not.toHaveBeenCalled();
			// eslint-disable-next-line no-await-in-loop
			await type(element, valid);
			// eslint-disable-next-line no-await-in-loop
			await blur(element);
			expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: valid, valueDataType: dataType });
		}
	});

	it.each([
		["Date", "2026-13-01"],
		["Date", "2026-02-30"],
		["DateTime", "2026-04-31T09:30:00Z"],
		["DateTime", "2026-11-22T24:00:00Z"],
		["DateTime", "2026-11-22T09:30:00+09:99"],
		["Time", "25:00"],
		["Time", "12:61:00"],
		["Time", "12:00:60"]
	])("discards a typed %s that doesn't exist, which Apex can't parse: %s", async (dataType, text) => {
		const { element, onChange } = await render({ type: dataType });

		await type(element, text);
		await blur(element);

		expect(onChange).not.toHaveBeenCalled();
	});

	it("trims spaces around typed literals that aren't text, which Apex can't parse, and keeps text as typed", async () => {
		const number = await render({ type: "Number" });
		const date = await render({ type: "Date", allowsDateLiterals: true });
		const text = await render({ type: "String" });

		await type(number.element, " 42 ");
		await blur(number.element);
		await type(date.element, " TODAY");
		await blur(date.element);
		await type(text.element, " padded ");
		await blur(text.element);

		expect(lastChange(number.onChange)).toEqual({ name: "accessLevel", value: "42", valueDataType: "Number" });
		expect(lastChange(date.onChange)).toEqual({ name: "accessLevel", value: "TODAY", valueDataType: "Date" });
		expect(lastChange(text.onChange)).toEqual({ name: "accessLevel", value: " padded ", valueDataType: "String" });
	});

	it("takes SOQL date literals in a date input that allows them", async () => {
		const { element, onChange } = await render({ type: "Date", allowsDateLiterals: true });

		await type(element, "LAST_N_DAYS:30");
		await blur(element);

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "LAST_N_DAYS:30", valueDataType: "Date" });
	});

	it("takes a record collection of any object in a text collection input that accepts records", async () => {
		const { element, onChange } = await render({ isCollection: true, acceptsRecords: true });

		await open(element);
		option(element, "accountsVar").click();
		await flush();

		expect(lastChange(onChange)).toEqual({
			name: "accessLevel",
			value: "accountsVar",
			valueDataType: "reference",
			objectType: "Account",
			isCollection: true
		});
	});

	it("discards typed values a record input wouldn't offer, keeping the previous value", async () => {
		const { element, onChange } = await render({
			name: "record",
			type: "SObject",
			isCollection: false,
			value: "accountVar",
			valueDataType: "reference"
		});

		for (const text of ["abc", "{!accountsVar}", "{!textVar}", "{!deletedVar}"]) {
			// eslint-disable-next-line no-await-in-loop
			await editPill(element);
			// eslint-disable-next-line no-await-in-loop
			await type(element, text);
			// eslint-disable-next-line no-await-in-loop
			await blur(element);
			expect(pillLabel(element)).toBe("accountVar");
		}
		expect(onChange).not.toHaveBeenCalled();

		await editPill(element);
		await type(element, "{!contactVar}");
		await blur(element);
		expect(lastChange(onChange)).toMatchObject({ value: "contactVar", objectType: "Contact" });
	});

	it("only takes its picklist values when typed in picklist-only mode", async () => {
		const picklistValues = [{ label: "Erp_Id__c", value: "Erp_Id__c" }];
		const { element, onChange } = await render({ isPicklistOnly: true, picklistValues });

		for (const text of ["{!textVar}", "Not_A_Field__c"]) {
			// eslint-disable-next-line no-await-in-loop
			await open(element);
			// eslint-disable-next-line no-await-in-loop
			await type(element, text);
			// eslint-disable-next-line no-await-in-loop
			await blur(element);
		}
		expect(onChange).not.toHaveBeenCalled();
		expect(input(element).value).toBe("");

		await open(element);
		await type(element, "Erp_Id__c");
		await blur(element);
		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: "Erp_Id__c", valueDataType: "String" });
	});

	it("saves global constants with their own data type, as Flow Builder requires", async () => {
		const { element, onChange } = await render();
		await open(element);

		option(element, "Blank Value (Empty String)").click();
		await flush();
		expect(lastChange(onChange)).toEqual({
			name: "accessLevel",
			value: "$GlobalConstant.EmptyString",
			valueDataType: "String"
		});

		const boolean = await render({ name: "allOrNone", type: "Boolean" });
		await type(boolean.element, "{!$GlobalConstant.False}");
		await blur(boolean.element);
		expect(lastChange(boolean.onChange)).toEqual({
			name: "allOrNone",
			value: "$GlobalConstant.False",
			valueDataType: "Boolean"
		});
	});

	it("rejects a typed resource of another type, restoring the previous value", async () => {
		const { element, onChange } = await render();

		await type(element, "{!$GlobalConstant.False}");
		await blur(element);

		expect(onChange).not.toHaveBeenCalled();
		expect(input(element).value).toBe("");
	});

	it("clears the value when the text is erased", async () => {
		const { element, onChange } = await render({ value: "SYSTEM_MODE", valueDataType: "String" });
		expect(input(element).value).toBe("SYSTEM_MODE");
		await open(element);

		await type(element, "");
		await blur(element);

		expect(lastChange(onChange)).toEqual({ name: "accessLevel", value: null, valueDataType: null });
	});

	it("does not re-emit an unchanged value", async () => {
		const { element, onChange } = await render({ value: "SYSTEM_MODE", valueDataType: "String" });
		await open(element);

		await blur(element);

		expect(onChange).not.toHaveBeenCalled();
	});

	it("shows existing references as pills, with resolved labels", async () => {
		const { element } = await render({ value: "accountVar.Owner.Email", valueDataType: "reference" });

		expect(pillLabel(element)).toBe("accountVar > Owner ID > Email");
		expect(element.shadowRoot.querySelector(".picker-pill lightning-icon").iconName).toBe("utility:text");
		const remove = element.shadowRoot.querySelector(".picker-pill-remove");
		expect(remove.alternativeText).toBe("Remove accountVar > Owner ID > Email");
	});

	it("shows global constants as pills", async () => {
		const { element } = await render({ type: "Boolean", value: "$GlobalConstant.True", valueDataType: "Boolean" });
		expect(pillLabel(element)).toBe("True");
	});

	it("shows unknown references as-is", async () => {
		const { element } = await render({ value: "deletedVar", valueDataType: "reference" });

		expect(pillLabel(element)).toBe("deletedVar");
	});

	it("edits a pill's reference when clicked", async () => {
		const { element } = await render({ value: "accountVar.Owner.Email", valueDataType: "reference" });

		await editPill(element);

		expect(input(element).value).toBe("{!accountVar.Owner.Email}");
		expect(optionLabels(element)).toEqual(["Email"]);
		const icons = [...option(element, "Email").querySelectorAll("lightning-icon")].map((icon) => icon.iconName);
		expect(icons).toContain("utility:check");
	});

	it("flags a required input once it's left empty, like Flow Builder's own inputs", async () => {
		const { element } = await render({ required: true });
		const help = () => element.shadowRoot.querySelector(".slds-form-element__help")?.textContent;
		expect(help()).toBeUndefined();

		await open(element);
		await blur(element);

		expect(help()).toBe("Enter a value.");
		element.value = "textVar";
		element.valueDataType = "reference";
		await flush();
		expect(help()).toBeUndefined();
	});

	it("shows an error message", async () => {
		const { element } = await render({ errorMessage: "Enter a valid value." });

		expect(element.shadowRoot.querySelector(".slds-form-element").classList).toContain("slds-has-error");
		expect(element.shadowRoot.querySelector(".slds-form-element__help").textContent).toBe("Enter a valid value.");
	});

	it("exposes its inputs, and keeps focus in the input while the menu is clicked", async () => {
		const { element } = await render({ value: "textVar", valueDataType: "reference" });
		expect(element.value).toBe("textVar");
		expect(element.valueDataType).toBe("reference");
		expect(element.builderContext).toEqual(CONTEXT.builderContext);

		await editPill(element);
		const mouseDown = new CustomEvent("mousedown", { cancelable: true });
		element.shadowRoot.querySelector('[role="listbox"]').dispatchEvent(mouseDown);

		expect(mouseDown.defaultPrevented).toBe(true);
	});

	it("relabels Get Records outputs when labels arrive while the menu is open", async () => {
		const lead = { label: "Lead", labelPlural: "Leads" };
		mockDescribe.mockImplementation((objectApiName) => {
			return objectApiName === "Lead" ? Promise.resolve(lead) : Promise.reject(new Error("nope"));
		});
		const { element } = await render({ type: "SObject", isCollection: true });
		await open(element);

		const lookup = { getFirstRecordOnly: false, storeOutputAutomatically: true };
		const recordLookups = [
			{ ...lookup, name: "Get_Leads", label: "Get Leads", object: "Lead" },
			{ ...lookup, name: "Get_Things", label: "Get Things", object: "Thing__c" }
		];
		element.builderContext = { ...CONTEXT.builderContext, recordLookups };
		await flush();

		expect(optionLabels(element)).toEqual(
			expect.arrayContaining(["Leads from Get Leads", "Thing__c from Get Things"])
		);
	});

	it("scopes resources to the element being edited, and labels the triggering record", async () => {
		const start = {
			...CONTEXT.builderContext.start,
			object: "Account",
			triggerType: "RecordAfterSave",
			recordTriggerType: "Update"
		};
		const { element } = await render({
			elementName: "Create_Account",
			builderContext: { ...CONTEXT.builderContext, start }
		});

		await open(element);

		expect(optionLabels(element)).toEqual(
			expect.arrayContaining(["Triggering Account", "Prior Values of Triggering Account"])
		);
		expect(optionLabels(element)).not.toContain("Current Item from Loop Loop Accounts");
	});

	it("retries a describe that failed", async () => {
		const lookup = { getFirstRecordOnly: false, storeOutputAutomatically: true };
		const recordLookups = [{ ...lookup, name: "Get_Opps", label: "Get Opps", object: "Opportunity" }];
		const builderContext = { ...CONTEXT.builderContext, recordLookups };
		mockDescribe.mockImplementation(() => Promise.reject(new Error("nope")));
		const { element } = await render({ type: "SObject", isCollection: true, builderContext });

		mockDescribe.mockImplementation(() => Promise.resolve({ label: "Opportunity", labelPlural: "Opportunities" }));
		element.builderContext = { ...builderContext };
		await open(element);

		expect(optionLabels(element)).toContain("Opportunities from Get Opps");
	});

	it("shows the latest value when an earlier one resolves late", async () => {
		let resolveCase;
		mockDescribe.mockImplementation((objectApiName) => {
			return objectApiName === "Case"
				? new Promise((resolve) => {
						resolveCase = resolve;
					})
				: Promise.resolve(DESCRIBES[objectApiName]);
		});
		const caseVar = { name: "caseVar", dataType: "SObject", objectType: "Case", isCollection: false };
		const variables = [...CONTEXT.builderContext.variables, caseVar];
		const builderContext = { ...CONTEXT.builderContext, variables };
		const { element } = await render({ builderContext, value: "caseVar.Subject", valueDataType: "reference" });

		element.value = "textVar";
		await flush();
		const subject = { apiName: "Subject", dataType: "String", label: "Subject", referenceToInfos: [] };
		resolveCase({ apiName: "Case", fields: { Subject: subject } });
		await flush();

		expect(pillLabel(element)).toBe("textVar");
	});

	it("shows an empty drill-down when a record can't be described, and still lets the user back out", async () => {
		mockDescribe.mockImplementation(() => Promise.reject(new Error("nope")));
		const { element, onChange } = await render({
			builderContext: { ...CONTEXT.builderContext, recordLookups: [] }
		});
		await open(element);

		option(element, "contactVar").click();
		await flush();

		expect(input(element).value).toBe("{!contactVar.");
		expect(options(element)).toHaveLength(0);
		expect(element.shadowRoot.querySelector(".picker-empty").textContent).toContain(
			"couldn't find any matching resources"
		);
		element.shadowRoot
			.querySelector('lightning-breadcrumb[data-index="-1"]')
			.dispatchEvent(new CustomEvent("click"));
		await flush();
		expect(optionLabels(element)).toContain("textVar");
		expect(onChange).not.toHaveBeenCalled();
	});
});
