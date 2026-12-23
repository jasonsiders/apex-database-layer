import { LightningElement, api, wire } from "lwc";
import { getObjectInfos } from "lightning/uiObjectInfoApi";
import {
	DATE_LITERAL_PATTERN,
	filterSections,
	findItem,
	getChildSections,
	getRootSections,
	GLOBAL_CONSTANT_PREFIX,
	isAssignable,
	parseInput,
	parsePath,
	REFERENCE,
	REQUIRED_ERROR,
	resolveItem
} from "c/flowResourceMenu";

// The text each typed input takes as a literal of its type; anything else is text. Dates also need a real day,
// which isCalendarDate checks
const LITERAL_PATTERNS = {
	Boolean: /^(true|false)$/i,
	Date: /^\d{4}-\d{2}-\d{2}$/,
	DateTime: /^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d{1,3})?)?(Z|[+-]([01]\d|2[0-3]):?[0-5]\d)$/,
	Number: /^[+-]?(\d+(\.\d*)?|\.\d+)$/,
	Time: /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d{1,3})?)?Z?$/
};
// Rendering every match, ex: an org's 1,500+ objects, each with an icon, slows every keystroke
const MAX_OPTIONS = 200;
const ROOT_LABEL = "All Resources";

/**
 * @description A promise with its `resolve` and `reject`, like `Promise.withResolvers`, which Chrome before 119 and
 * Safari before 17.4 lack
 * @returns {Object} `{ promise, resolve, reject }`
 */
function initDeferred() {
	const deferred = {};
	deferred.promise = new Promise((resolve, reject) => {
		Object.assign(deferred, { resolve, reject });
	});
	return deferred;
}

/**
 * @description The data type of typed text: the input's type, if the text is a literal of it, or else text
 * @param {String} text The typed text
 * @param {String} type The input's data type
 * @param {Boolean} allowsDateLiterals Whether a date input also takes SOQL date literals
 * @returns {String} The literal's data type
 */
function toLiteralType(text, type, allowsDateLiterals) {
	const trimmed = text.trim();
	const isDateType = ["Date", "DateTime"].includes(type);
	const isDateLiteral = allowsDateLiterals && isDateType && DATE_LITERAL_PATTERN.test(trimmed);
	const isLiteral = LITERAL_PATTERNS[type]?.test(trimmed) && (!isDateType || isCalendarDate(trimmed));
	return isDateLiteral || isLiteral ? type : "String";
}

/**
 * @description Whether a date's day exists, ex: not 2026-02-30, which Apex can't parse. Years before 100 fail, since
 * Date.UTC reads them as 19xx
 * @param {String} text A Date or DateTime literal, which starts with `yyyy-mm-dd`
 * @returns {Boolean} True if the day exists
 */
function isCalendarDate(text) {
	const day = text.slice(0, 10);
	const [year, month, date] = day.split("-").map(Number);
	const timestamp = Date.UTC(year, month - 1, date);
	return new Date(timestamp).toISOString().startsWith(day);
}

/**
 * @description Keeps the first options across a menu's sections, in order
 * @param {Array} sections The menu's sections
 * @param {Number} limit The most options to keep
 * @returns {Array} The sections, cut off after `limit` options, without any left empty
 */
function limitSections(sections, limit) {
	let remaining = limit;
	return sections
		.map((section) => {
			const items = section.items.slice(0, remaining);
			remaining -= items.length;
			return { ...section, items };
		})
		.filter((section) => section.items.length);
}

/**
 * @description The data type Flow Builder expects for a resource. Global constants keep their own type.
 * @param {Object} item The chosen resource
 * @returns {String} The constant's data type, or `reference`
 */
function toValueDataType(item) {
	const isConstant = item.value.startsWith(GLOBAL_CONSTANT_PREFIX);
	return isConstant ? item.dataType : REFERENCE;
}

/**
 * @description Flow Builder's resource picker, for Custom Property Editors: a combobox that searches the flow's
 * resources, drills into records, action outputs, and global variables, and accepts literal values. Fires `change`
 * with `{ name, value, valueDataType }`, where `valueDataType` is `reference` for resources.
 */
export default class FlowResourcePicker extends LightningElement {
	/**
	 * @description Whether a collection input also takes record collections, ex: for their IDs; `objectType` limits
	 * them to one object
	 * @type {Boolean}
	 */
	@api acceptsRecords = false;
	/**
	 * @description Whether a Date or DateTime input also takes SOQL date literals, ex: `LAST_N_DAYS:30`
	 * @type {Boolean}
	 */
	@api allowsDateLiterals = false;
	/**
	 * @description The CPE's `automaticOutputVariables`, for drilling into action outputs
	 * @type {Object}
	 */
	@api automaticOutputVariables;
	/**
	 * @description Greys out the input and keeps its menu closed, ex: until a condition's operator is picked
	 * @type {Boolean}
	 */
	@api disabled = false;
	/**
	 * @description The CPE's `elementInfo.apiName`, so only resources available at this point in the flow are offered
	 * @type {String}
	 */
	@api elementName;
	/**
	 * @description Shown below the input, from the CPE's `validate()`
	 * @type {String}
	 */
	@api errorMessage;
	/**
	 * @description Shown in an info tooltip beside the label
	 * @type {String}
	 */
	@api helpText;
	/**
	 * @description Whether the record input takes a collection; unset accepts either, like Update Records
	 * @type {Boolean}
	 */
	@api isCollection;
	/**
	 * @description Lists only the picklist values, without flow resources, like Flow Builder's field pickers
	 * @type {Boolean}
	 */
	@api isPicklistOnly = false;
	/**
	 * @description The input's label
	 * @type {String}
	 */
	@api label;
	/**
	 * @description The input's name, echoed in `change` events
	 * @type {String}
	 */
	@api name;
	/**
	 * @description Restricts record inputs to one object; any object if blank
	 * @type {String}
	 */
	@api objectType;
	/**
	 * @description Literal choices, listed first as "Picklist Values": `[{ label, value, description?, icon? }]`
	 * @type {Array}
	 */
	@api picklistValues;
	/**
	 * @description Flow Builder's own placeholder, by default
	 * @type {String}
	 */
	@api placeholder = "Enter value or search resources...";
	/**
	 * @description Marks the label with an asterisk
	 * @type {Boolean}
	 */
	@api required = false;
	/**
	 * @description The Flow data type of the resources the input accepts, ex: `String` or `SObject`; typed values save
	 * as text
	 * @type {String}
	 */
	@api type = "String";
	/**
	 * @description `label-hidden` keeps the label for screen readers only, beside any required asterisk
	 * @type {String}
	 */
	@api variant;

	_activeIndex = -1;
	_builderContext;
	_describeNames;
	_describesByObject = new Map();
	_isDirty = false;
	_isEditing = false;
	_isTouched = false;
	_isOpen = false;
	_loadOptions;
	_matchCount = 0;
	_menuLoad = Promise.resolve();
	_objectLabels = {};
	_refreshId = 0;
	_requestId = 0;
	_sections = [];
	_selection = null;
	_shouldFocus = false;
	_text = "";
	_trail = [];
	_value;
	_valueDataType;

	// **** LIFECYCLE **** //
	/**
	 * @description Moves focus back into the input once it renders, ex: after the pill it replaces is clicked
	 */
	renderedCallback() {
		if (this._shouldFocus) {
			this._shouldFocus = false;
			this.template.querySelector('input[role="combobox"]')?.focus();
		}
	}

	// **** GETTERS **** //
	get activeDescendant() {
		return this._activeIndex >= 0 ? `option-${this._activeIndex}` : null;
	}

	get comboboxClass() {
		const openClass = this.isOpen ? " slds-is-open" : "";
		return "slds-combobox slds-dropdown-trigger slds-dropdown-trigger_click" + openClass;
	}

	get context() {
		return {
			automaticOutputVariables: this.automaticOutputVariables,
			builderContext: this._builderContext,
			elementName: this.elementName,
			objectLabels: this._objectLabels
		};
	}

	get crumbs() {
		const root = { index: -1, label: ROOT_LABEL };
		const steps = this._trail.map((step, index) => ({ index, label: step.label }));
		return [root, ...steps];
	}

	get dropdownClass() {
		// Flow Builder's resource menu runs its header to the edges; its field pickers keep SLDS's padding
		const paddingClass = this.isPicklistOnly ? "" : " slds-p-vertical_none";
		return "slds-dropdown slds-dropdown_length-10 slds-dropdown_fluid" + paddingClass;
	}

	get error() {
		// Like Flow Builder's own inputs, a required one flags itself once it's left empty
		const isMissing = this.required && this._isTouched && this._value == null;
		return this.errorMessage ?? (isMissing ? REQUIRED_ERROR : null);
	}

	get expanded() {
		return String(this.isOpen);
	}

	get formElementClass() {
		const errorClass = this.error ? " slds-has-error" : "";
		return "slds-form-element" + errorClass;
	}

	get groupClass() {
		return "slds-listbox slds-listbox_vertical" + (this.isPicklistOnly ? "" : " picker-group");
	}

	get hasCrumbs() {
		return this._trail.length > 0;
	}

	get hasOptions() {
		return this._sections.length > 0;
	}

	get iconSize() {
		return this.isPicklistOnly ? "xx-small" : "x-small";
	}

	get isOpen() {
		// Like Flow Builder's field pickers, a picklist with nothing to offer stays closed
		return this._isOpen && (this.hasOptions || !this.isPicklistOnly);
	}

	get isResourceMenu() {
		return !this.isPicklistOnly;
	}

	get labelTextClass() {
		return this.variant === "label-hidden" ? "slds-assistive-text" : "";
	}

	/**
	 * @description The menu's sections, with each option's DOM id, highlight, and checkmark for the current value
	 * @returns {Array} Sections of options, ready for the template
	 */
	get menu() {
		let offset = 0;
		return this._sections.map((section) => {
			const menuSection = this._initMenuSection(section, offset);
			offset += section.items.length;
			return menuSection;
		});
	}

	get optionTextClass() {
		return this.isPicklistOnly ? "slds-listbox__option-text slds-listbox__option-text_entity" : "slds-truncate";
	}

	get options() {
		return this._sections.flatMap((section) => section.items);
	}

	get removeLabel() {
		return `Remove ${this._selection?.pathLabel}`;
	}

	get selection() {
		return this._selection;
	}

	get showPill() {
		return Boolean(this._selection) && !this._isEditing;
	}

	get target() {
		return {
			acceptsRecords: this.acceptsRecords,
			dataType: this.type,
			isCollection: this.isCollection,
			isPicklistOnly: this.isPicklistOnly,
			objectType: this.objectType,
			picklistValues: this.picklistValues
		};
	}

	get text() {
		return this._text;
	}

	/**
	 * @description Says how many matches the menu leaves out, if any
	 * @returns {String} The note, or null when every match is listed
	 */
	get truncationNote() {
		const shownCount = this.options.length;
		const isTruncated = this._matchCount > shownCount;
		const shown = shownCount.toLocaleString();
		const total = this._matchCount.toLocaleString();
		return isTruncated ? `Showing ${shown} of ${total}. Type to narrow.` : null;
	}

	// **** API SETTERS **** //
	/**
	 * @description The CPE's `builderContext`: the flow's resources
	 * @type {Object}
	 */
	@api
	get builderContext() {
		return this._builderContext;
	}
	set builderContext(value) {
		this._builderContext = value;
		this._loadObjectLabels();
		this._refreshSelection();
	}

	/**
	 * @description Lists the host's own options in place of the flow's resources, ex: an object's fields:
	 * `(parentPath) => Promise<{ parent, sections }>`. `parentPath` is a dotted path, blank at the top; `parent` is the
	 * drilled-into option's `{ value, pathLabel, trailLabels? }`, or null; each section is `{ label, items }`, and each item
	 * `{ key, value, label, pathLabel, icon, description?, drillValue?, isDrillable?, isSelectable? }`. Typed text is a dotted path,
	 * and picked options show as pills.
	 * @type {Function}
	 */
	@api
	get loadOptions() {
		return this._loadOptions;
	}
	set loadOptions(value) {
		this._loadOptions = value;
		this._refreshSelection();
	}

	/**
	 * @description The input's current value: a reference path, or a literal
	 * @type {String}
	 */
	@api
	get value() {
		return this._value;
	}
	set value(value) {
		this._value = value;
		this._refreshSelection();
	}

	/**
	 * @description `reference` for resources, else the literal's data type
	 * @type {String}
	 */
	@api
	get valueDataType() {
		return this._valueDataType;
	}
	set valueDataType(value) {
		this._valueDataType = value;
		this._refreshSelection();
	}

	// **** WIRED **** //
	/**
	 * @description Settles each pending describe; results arrive in the order their objects were requested.
	 * @param {Object} response The wire's `{ data, error }`
	 */
	@wire(getObjectInfos, { objectApiNames: "$_describeNames" })
	wiredDescribes({ data, error }) {
		this._describeNames?.forEach((objectApiName, index) => {
			const response = data?.results?.[index];
			this._settleDescribe(objectApiName, response, error);
		});
	}

	// **** HANDLERS **** //
	/**
	 * @description Reopens the menu on a click, like a combobox, since focus stays in the input after Escape closes it
	 */
	handleClick() {
		this._open();
	}

	/**
	 * @description Climbs back up the drill-down to the clicked step
	 * @param {Event} event Click on a breadcrumb, whose `data-index` is -1 for All Resources
	 */
	handleCrumbClick(event) {
		const index = Number(event.currentTarget.dataset.index);
		const step = this._trail[index];
		this._text = step ? this._toDrillText(step.value) : "";
		this._shouldFocus = true;
		this._loadMenu();
	}

	/**
	 * @description Opens the menu, like Flow Builder's picker does on focus
	 */
	handleFocus() {
		this._open();
	}

	/**
	 * @description Saves the typed text once focus leaves the whole combobox, not just moves within it
	 * @param {FocusEvent} event The focusout event
	 */
	handleFocusOut(event) {
		const combobox = this.template.querySelector(".slds-combobox");
		// Swapping the pill for the input blurs the pill's edit link, which isn't focus leaving
		const isPillSwap = event.target.classList.contains("picker-pill-edit");
		if (!isPillSwap && !combobox?.contains(event.relatedTarget)) {
			this._isTouched = true;
			this._commitText();
		}
	}

	/**
	 * @description Searches, or drills via typed merge fields, as the user types
	 * @param {Event} event Input on the text field
	 */
	handleInput(event) {
		this._isDirty = true;
		// The highlighted option belongs to the old text, so ArrowRight can't drill into it while the new menu loads
		this._activeIndex = -1;
		this._text = event.target.value;
		this._isOpen = true;
		this._loadMenu();
	}

	/**
	 * @description Arrow keys move the highlight, ArrowRight drills into it, Enter chooses it, and Escape closes the
	 * menu
	 * @param {KeyboardEvent} event Keydown on the text field
	 */
	handleKeyDown(event) {
		const activeOption = this.isOpen ? this.options[this._activeIndex] : null;
		const actions = {
			ArrowDown: () => this._moveActive(1),
			ArrowUp: () => this._moveActive(-1),
			// Otherwise ArrowRight moves the caret, so keyboard users can drill into a row that Enter selects
			ArrowRight: activeOption?.isDrillable ? () => this._drill(activeOption) : null,
			Enter: () => this._chooseActive(),
			// Flow Builder closes its editor on Escape, so an open menu keeps it; a closed one passes it on
			Escape: this.isOpen ? () => this._dismiss(event) : null
		};
		const action = actions[event.key];
		if (action) {
			event.preventDefault();
			action();
		}
	}

	/**
	 * @description Keeps focus in the input, so choosing an option doesn't commit the typed text first
	 * @param {MouseEvent} event Mousedown inside the menu
	 */
	handleListMouseDown(event) {
		event.preventDefault();
	}

	/**
	 * @description Selects the clicked option, or drills into it
	 * @param {Event} event Click on an option, whose `data-key` identifies it
	 */
	handleOptionClick(event) {
		const key = event.currentTarget.dataset.key;
		const item = this.options.find((option) => option.key === key);
		const chevron = event.target.closest('[data-role="drill"]');
		if (chevron) {
			this._drill(item);
		} else {
			this._choose(item);
		}
	}

	/**
	 * @description Edits the pill's reference as a merge field, like Flow Builder
	 * @param {Event} event Click on the pill's label
	 */
	handlePillClick(event) {
		event.preventDefault();
		// Unlike the input and the remove button, the pill's link has no disabled state of its own
		if (!this.disabled) {
			this._editSelection();
		}
	}

	/**
	 * @description Clears the value
	 */
	handlePillRemove() {
		this._selection = null;
		this._text = "";
		this._shouldFocus = true;
		this._setValue(null, null);
	}

	// **** PRIVATE **** //
	/**
	 * @description Describes an object on demand: adding it to the wire's objects fetches it, and Lightning Data
	 * Service caches it across pickers. Objects are only ever appended, so results line up with them by position.
	 * @param {String} objectApiName The object to describe
	 * @returns {Promise<Object>} The object's UI API object info
	 */
	_describeObject = (objectApiName) => {
		if (!this._describesByObject.has(objectApiName)) {
			const names = this._describeNames ?? [];
			const isNew = !names.includes(objectApiName);
			const deferred = initDeferred();
			this._describesByObject.set(objectApiName, deferred);
			// A new array even when retrying, so the wire fetches again
			this._describeNames = isNew ? [...names, objectApiName] : [...names];
		}
		return this._describesByObject.get(objectApiName).promise;
	};

	/**
	 * @description Selects a selectable item, or drills into a container.
	 * @param {Object} item The chosen menu item
	 */
	_choose(item) {
		if (item?.isSelectable) {
			this._select(item);
		} else if (item?.isDrillable) {
			this._drill(item);
		}
	}

	/**
	 * @description Chooses the highlighted option, or commits the typed text if none is highlighted.
	 */
	async _chooseActive() {
		// Waits for the latest load, so Enter doesn't choose an option the typing replaced
		await this._menuLoad;
		const item = this.options[this._activeIndex];
		if (item) {
			this._choose(item);
		} else {
			this._commitText();
		}
	}

	/**
	 * @description Closes the menu without changing the value.
	 */
	_close() {
		this._isOpen = false;
		this._activeIndex = -1;
	}

	/**
	 * @description Saves anything the user typed, then closes the menu. Drilling by click only navigates, so the text
	 * it leaves, ex: `{!accountVar.`, gives way to the current value again.
	 */
	_commitText() {
		if (this._isDirty || this._isEditing) {
			this._saveText();
		} else {
			this._refreshSelection();
		}
		this._endEditing();
	}

	/**
	 * @description Closes the menu on Escape, keeping the key from Flow Builder's editor
	 * @param {KeyboardEvent} event The Escape keydown
	 */
	_dismiss(event) {
		event.stopPropagation();
		this._close();
	}

	/**
	 * @description Lists a container's children; a host option drills to `drillValue` when it differs from the value
	 * it selects, ex: a lookup selects `AccountId` and drills into `Account`
	 * @param {Object} item The container
	 */
	_drill(item) {
		this._text = this._toDrillText(item.drillValue ?? item.value);
		this._loadMenu();
	}

	/**
	 * @description Fires `change` with the current value
	 * @param {Object} selection For references, the chosen item; records add its `objectType` and `isCollection`
	 */
	_dispatchChange(selection) {
		const { objectType, isCollection } = selection ?? {};
		const change = { name: this.name, value: this._value, valueDataType: this._valueDataType };
		const detail = objectType ? { ...change, objectType, isCollection } : change;
		this.dispatchEvent(new CustomEvent("change", { detail }));
	}

	/**
	 * @description Edits the pill's reference as typed text: a dotted path for the host's options, or else a merge field
	 */
	_editSelection() {
		this._isEditing = true;
		const path = this._selection.value;
		this._text = this._loadOptions ? path : `{!${path}}`;
		this._shouldFocus = true;
		this._open();
	}

	/**
	 * @description Ends typing and closes the menu, once the value is saved or restored.
	 */
	_endEditing() {
		this._isDirty = false;
		this._isEditing = false;
		this._close();
	}

	/**
	 * @description Rebuilds the menu for the current text, remembering the load so keys can wait for it
	 */
	_loadMenu() {
		this._menuLoad = this._buildMenu();
	}

	/**
	 * @description Builds the menu for the current text: the first matching options in the drilled-into item, or at
	 * the top
	 */
	async _buildMenu() {
		const requestId = ++this._requestId;
		const { parentPath, path, searchTerm } = this._parseText();
		const { parent, sections } = this._loadOptions
			? await this._loadOptions(parentPath)
			: await this._loadResources(parentPath);
		// An unresolved parent (ex: "$GlobalConstant") searches the root for the whole path instead
		const term = parent || !parentPath ? searchTerm : path;
		// An older load can finish after a newer one, so only the newest shows
		if (requestId === this._requestId) {
			this._showMenu(parent, sections, term);
		}
	}

	/**
	 * @description The option to highlight. Like Flow Builder, a resource menu highlights nothing, and a field picker
	 * highlights the option the user typed, else the current value if listed, else the first option, so Enter saves
	 * what Tab would, and Enter on open doesn't swap the value.
	 * @returns {Number} The option's index, or -1 for none
	 */
	_findActiveIndex() {
		const typedIndex = this._findTypedIndex();
		const currentIndex = this.options.findIndex((item) => item.value === this._value);
		const preferredIndex = typedIndex >= 0 ? typedIndex : currentIndex;
		return this.isPicklistOnly && this.options.length > 0 ? Math.max(preferredIndex, 0) : -1;
	}

	/**
	 * @description Finds the option whose label or value is the typed text, ignoring case like the search does
	 * @returns {Number} The option's index, or -1 for none
	 */
	_findTypedIndex() {
		const typedText = this._text.trim().toLowerCase();
		const isTyped = (name) => name?.toLowerCase() === typedText;
		return this.options.findIndex((item) => isTyped(item.label) || isTyped(item.value));
	}

	/**
	 * @description Lists the flow's resources in the drilled-into item, or at the root
	 * @param {String} parentPath The drilled-into item's path, blank at the root
	 * @returns {Promise<Object>} `{ parent, sections }`, where `parent` is null at the root or if it doesn't resolve
	 */
	async _loadResources(parentPath) {
		const parent = parentPath ? await resolveItem(parentPath, this.context, this._describeObject) : null;
		const sections = parent
			? await getChildSections(parent, this.context, this.target, this._describeObject)
			: getRootSections(this.context, this.target);
		return { parent, sections };
	}

	/**
	 * @description Fetches the labels of the triggering object and of objects queried by Get Records elements, to label
	 * their resources like Flow Builder.
	 */
	async _loadObjectLabels() {
		const objectApiNames = this._findLabeledObjects();
		const requests = objectApiNames.map((objectApiName) => this._loadObjectLabel(objectApiName));
		const entries = await Promise.all(requests);
		const labeledEntries = entries.filter(Boolean);
		this._objectLabels = Object.fromEntries(labeledEntries);
		if (this._isOpen) {
			this._loadMenu();
		}
	}

	/**
	 * @description Fetches an object's labels
	 * @param {String} objectApiName The object
	 * @returns {Promise<Array>} `[objectApiName, { label, labelPlural }]`, or null if the object can't be described
	 */
	_loadObjectLabel(objectApiName) {
		// Without labels, outputs fall back to the object's API name, as the menu still works
		return this._describeObject(objectApiName)
			.then((describe) => [objectApiName, { label: describe.label, labelPlural: describe.labelPlural }])
			.catch(() => null);
	}

	/**
	 * @description Lists the objects whose labels name resources: the triggering object, and those Get Records
	 * elements query
	 * @returns {Array} The objects' API names, each once
	 */
	_findLabeledObjects() {
		const lookupObjects = (this._builderContext?.recordLookups ?? []).map((lookup) => lookup.object);
		const triggerObject = this._builderContext?.start?.object;
		const objectApiNames = [...lookupObjects, triggerObject].filter(Boolean);
		const uniqueNames = new Set(objectApiNames);
		return [...uniqueNames];
	}

	/**
	 * @description Builds the breadcrumb trail for a drilled-into item.
	 * @param {Object} parent The drilled-into item, or null at the root
	 * @returns {Array} `{ label, value }` for each step
	 */
	_initTrail(parent) {
		// A host's trailLabels keep a label that contains the separator in one breadcrumb
		const labels = parent?.trailLabels ?? parent?.pathLabel?.split(" > ") ?? [];
		const segments = parent?.value?.split(".") ?? [];
		return labels.map((label, index) => ({ label, value: segments.slice(0, index + 1).join(".") }));
	}

	/**
	 * @description Builds a menu section for the template
	 * @param {Object} section The section
	 * @param {Number} offset How many options the sections above it list
	 * @returns {Object} The section, with its options
	 */
	_initMenuSection(section, offset) {
		const items = section.items.map((item, position) => this._initOption(item, offset + position));
		// A section without a label, ex: a host's leading shortcut, has no header
		const hasHeader = this.isResourceMenu && Boolean(section.label);
		return { ...section, hasHeader, items };
	}

	/**
	 * @description Builds an option for the template, with its DOM id, highlight, and checkmark for the current value
	 * @param {Object} item The menu item
	 * @param {Number} index The option's position in the whole menu
	 * @returns {Object} The option
	 */
	_initOption(item, index) {
		const isActive = index === this._activeIndex;
		const activeClass = isActive ? " slds-has-focus" : "";
		// Field pickers list fields as SLDS entities, like Flow Builder's own
		const typeClass = this.isPicklistOnly ? " slds-listbox__option_entity" : " picker-option";
		return {
			...item,
			domId: `option-${index}`,
			isActive: String(isActive),
			isCurrent: item.value === this._value,
			className: "slds-media slds-media_center slds-listbox__option" + typeClass + activeClass
		};
	}

	/**
	 * @description Finds the item for a reference: one of the host's options, or a flow resource
	 * @param {String} path The reference path
	 * @returns {Promise<Object>} The item, or null if the path doesn't name one
	 */
	async _findItem(path) {
		const { parentPath } = parsePath(path);
		const level = this._loadOptions ? await this._loadOptions(parentPath) : null;
		return level ? (findItem(level.sections, path) ?? null) : resolveItem(path, this.context, this._describeObject);
	}

	/**
	 * @description Moves the highlight through the options, opening the menu first if it's closed. With nothing
	 * highlighted, down lands on the first option and up on the last.
	 * @param {Number} offset 1 to move down, -1 to move up
	 */
	async _moveActive(offset) {
		const wasOpen = this._isOpen;
		this._open();
		// Waits for the latest load, so the highlight lands on fresh options, not ones the typing replaced
		await this._menuLoad;
		const count = this.options.length;
		const currentIndex = offset < 0 ? Math.max(this._activeIndex, 0) : this._activeIndex;
		const nextIndex = wasOpen ? (currentIndex + offset + count) % count : Math.max(this._activeIndex, 0);
		this._activeIndex = count ? nextIndex : -1;
	}

	/**
	 * @description Opens the menu for the current text.
	 */
	_open() {
		const wasOpen = this._isOpen;
		this._isOpen = true;
		if (!wasOpen) {
			this._loadMenu();
		}
	}

	/**
	 * @description Reads the typed text: a dotted path through the host's options, or else a merge field or search term
	 * @returns {Object} `{ isReference, isComplete, path, parentPath, searchTerm }`
	 */
	_parseText() {
		return this._loadOptions ? parsePath(this._text) : parseInput(this._text);
	}

	/**
	 * @description Shows the current value: a pill for references, or text for literals.
	 */
	async _refreshSelection() {
		const refreshId = ++this._refreshId;
		const path = this._getSelectionPath();
		this._text = path || this._value == null ? "" : String(this._value);
		// Flow Builder sets builderContext, value, and valueDataType together, so only the last one's refresh resolves
		await Promise.resolve();
		const isLatest = refreshId === this._refreshId;
		const selection = isLatest && path ? await this._resolveSelection(path) : null;
		// A slow describe can resolve after a newer value arrives; only the newest is shown
		if (refreshId === this._refreshId) {
			this._selection = selection;
		}
	}

	/**
	 * @description The current value's path, if it shows as a pill: references, global constants, and host options
	 * @returns {String} The path, or null for a literal
	 */
	_getSelectionPath() {
		const isConstant = String(this._value).startsWith(GLOBAL_CONSTANT_PREFIX);
		const isPath = this._valueDataType === REFERENCE || isConstant || Boolean(this._loadOptions);
		return isPath ? this._value : null;
	}

	/**
	 * @description Saves the typed text as a reference (`{!path}`) or a literal of the input's type, ex: `42` in a
	 * Number input. An unfinished merge field (ex: `{!accountVar.`), or a literal the input doesn't take, is discarded,
	 * restoring the previous value.
	 */
	_saveText() {
		const parsed = this._parseText();
		const referencePath = parsed.isComplete ? parsed.path : null;
		const literal = this._toLiteral();
		if (referencePath) {
			this._selectReference(referencePath);
		} else if (this._isRejected(parsed, literal)) {
			this._refreshSelection();
		} else {
			this._setValue(literal.value, literal.dataType);
		}
	}

	/**
	 * @description Reads the typed text as a literal of the input's type, or else as text
	 * @returns {Object} `{ value, dataType, isLiteral }`, with a null value and data type when the text is blank
	 */
	_toLiteral() {
		const trimmed = this._text.trim();
		const hasText = trimmed !== "";
		const dataType = toLiteralType(this._text, this.type, this.allowsDateLiterals);
		// Apex parses other literals strictly, so spaces around them would fail every run
		const text = dataType === "String" ? this._text : trimmed;
		return { value: hasText ? text : null, dataType: hasText ? dataType : null, isLiteral: true };
	}

	/**
	 * @description Whether typed text can't be saved: an unfinished merge field, ex: `{!accountVar.`, or a literal
	 * the input doesn't take
	 * @param {Object} parsed The typed text, from `_parseText`
	 * @param {Object} literal The typed text as a literal, from `_toLiteral`
	 * @returns {Boolean} True if the previous value should be restored
	 */
	_isRejected(parsed, literal) {
		const isUnfinished = parsed.isReference && !parsed.isComplete;
		return isUnfinished || (literal.value != null && !isAssignable(literal, this.target));
	}

	/**
	 * @description Finds the item for a reference, falling back to the raw path if it no longer exists.
	 * @param {String} path The reference path
	 * @returns {Promise<Object>} The item to show as a pill
	 */
	async _resolveSelection(path) {
		// A deleted resource or inaccessible object still shows, as its raw path, so the user can replace it
		const item = await this._findItem(path).catch(() => null);
		return item ?? { value: path, pathLabel: path, icon: "utility:text" };
	}

	/**
	 * @description Settles a pending describe with the wire's result for its object; a failed describe is forgotten,
	 * so the next request for it retries
	 * @param {String} objectApiName The described object
	 * @param {Object} response The object's result, if the wire returned one
	 * @param {Object} error The wire's error, if the whole request failed
	 */
	_settleDescribe(objectApiName, response, error) {
		const request = this._describesByObject.get(objectApiName);
		const isSuccess = response?.statusCode === 200;
		const isFailure = Boolean(error) || (response != null && !isSuccess);
		if (isSuccess) {
			request?.resolve(response.result);
		} else if (isFailure) {
			this._describesByObject.delete(objectApiName);
			const describeError = new Error(`Couldn't describe ${objectApiName}`);
			request?.reject(describeError);
		}
	}

	/**
	 * @description Saves a menu item: literals as text, everything else as a reference.
	 * @param {Object} item The chosen item
	 */
	_select(item) {
		if (item.isLiteral) {
			this._selection = null;
			this._text = item.value;
			this._setValue(item.value, "String");
		} else {
			this._selection = item;
			this._text = "";
			const valueDataType = toValueDataType(item);
			this._setValue(item.value, valueDataType, item);
		}
		this._endEditing();
	}

	/**
	 * @description Saves a typed reference, showing it as a pill, if the input takes it like it would from the menu;
	 * otherwise restores the previous value
	 * @param {String} path The reference path
	 */
	async _selectReference(path) {
		this._text = "";
		// The raw path that stands in for a missing resource has no data type, so the input never takes it
		const item = await this._resolveSelection(path);
		const isAccepted = this._loadOptions ? Boolean(item.isSelectable) : isAssignable(item, this.target);
		if (isAccepted) {
			this._select(item);
		} else {
			this._refreshSelection();
		}
	}

	/**
	 * @description Saves a new value and fires `change`, unless the value is unchanged.
	 * @param {String} value The new value, or null to clear it
	 * @param {String} valueDataType `reference`, the literal's data type, or null
	 * @param {Object} selection For references, the chosen item; records add its `objectType` and `isCollection`
	 */
	_setValue(value, valueDataType, selection) {
		// The host's options are always paths, so only the value can change; hosts needn't pass a valueDataType
		const isSameType = Boolean(this._loadOptions) || valueDataType === this._valueDataType;
		const isUnchanged = value === this._value && isSameType;
		if (!isUnchanged) {
			this._value = value;
			this._valueDataType = valueDataType;
			this._dispatchChange(selection);
		}
	}

	/**
	 * @description Shows the options that match the search term, the first `MAX_OPTIONS` of them, with the drilled-into
	 * item's breadcrumbs
	 * @param {Object} parent The drilled-into item, or null at the root
	 * @param {Array} sections The options to search
	 * @param {String} term The search term
	 */
	_showMenu(parent, sections, term) {
		const matches = filterSections(sections, term);
		this._matchCount = matches.reduce((count, section) => count + section.items.length, 0);
		// shortcut: an exact match past MAX_OPTIONS isn't listed, so Enter can't pick it; keep it if that bites
		this._sections = limitSections(matches, MAX_OPTIONS);
		this._trail = this._initTrail(parent);
		this._activeIndex = this._findActiveIndex();
	}

	/**
	 * @description The text that drills into an item: a dotted path for the host's options, or else a merge field
	 * @param {String} path The item's path
	 * @returns {String} The text to show while drilled in, ex: `Account.` or `{!accountVar.`
	 */
	_toDrillText(path) {
		return this._loadOptions ? `${path}.` : `{!${path}.`;
	}
}
