/**
 * @description Builds the menus for `c-flow-resource-picker` from a Custom Property Editor's `builderContext`,
 * mirroring the categories, order, icons, and drill-down of Flow Builder's own resource picker.
 */
const DRILL_GLOBAL = "global";
const DRILL_OUTPUTS = "outputs";
const DRILL_RECORD = "record";
const ICON_RECORD = "utility:record_alt";
const ICON_RECORD_COLLECTION = "utility:record_collection";
const SOBJECT = "SObject";

// Flow Builder's own message for an empty required input, shared by the picker and the editors that validate it
export const REQUIRED_ERROR = "Enter a value.";
// The data type Flow Builder saves for an input set to a resource, not a typed-in value
export const REFERENCE = "reference";
// Shared, since creating a collator per comparison makes sorting large menus slow
const LABEL_COLLATOR = new Intl.Collator(undefined, { sensitivity: "base" });
const TYPE_ORDER = ["Boolean", "Currency", "Date", "DateTime", "Multipicklist", "Number", "Picklist", "String", "Time"];
// Flow passes these resources to an input of the key's type, ex: a Currency field to a Number input
const COMPATIBLE_TYPES = { Number: ["Currency", "Number"], String: ["Picklist", "String"] };
// SOQL's date literal grammar, ex: TODAY or LAST_N_DAYS:30, mirroring DatabaseLayerUtils.DATE_LITERAL_PATTERN in Apex
export const DATE_LITERAL_PATTERN = new RegExp(
	"^(YESTERDAY|TODAY|TOMORROW|(LAST|THIS|NEXT)_(WEEK|MONTH|QUARTER|YEAR|FISCAL_QUARTER|FISCAL_YEAR)|" +
		"(LAST|NEXT)_90_DAYS|(LAST_N|NEXT_N)_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS):\\d+|" +
		"N_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS)_AGO:\\d+)$",
	"i"
);

// UI API field data types that Flow treats as something other than text
const FLOW_TYPES_BY_FIELD_TYPE = {
	Boolean: "Boolean",
	Currency: "Currency",
	Date: "Date",
	DateTime: "DateTime",
	Double: "Number",
	Int: "Number",
	Long: "Number",
	MultiPicklist: "Multipicklist",
	Percent: "Number",
	Picklist: "Picklist",
	Time: "Time"
};

// automaticOutputVariables report data types in lowercase
const FLOW_TYPES_BY_OUTPUT_TYPE = {
	apex: "Apex",
	boolean: "Boolean",
	currency: "Currency",
	date: "Date",
	datetime: "DateTime",
	number: "Number",
	sobject: SOBJECT,
	string: "String"
};

const TYPE_ICONS = {
	Boolean: "utility:toggle",
	Currency: "utility:currency",
	Date: "utility:event",
	DateTime: "utility:date_time",
	Multipicklist: "utility:multi_picklist",
	Number: "utility:topic2",
	Picklist: "utility:picklist_type",
	Time: "utility:clock"
};

// shortcut: Flow Builder's $Api endpoints as of API v68.0; add new versions as they ship
const API_VERSIONS = [25, 30, 40, 50, 60, 70, 80, 90, 100, 110, 111];
for (let version = 120; version <= 680; version += 10) {
	API_VERSIONS.push(version);
}
const API_FIELDS = API_VERSIONS.flatMap((version) => [
	`Enterprise_Server_URL_${version}`,
	`Partner_Server_URL_${version}`
]);

// Flow Builder lists a fixed set of fields for each global variable, by API name
const GLOBAL_VARIABLES = [
	{ value: "$Api", label: "API", icon: "utility:system_and_global_variable", fields: { String: API_FIELDS.sort() } },
	{
		value: "$Flow",
		label: "Running Flow Interview",
		icon: "utility:flow",
		fields: {
			Date: ["CurrentDate"],
			DateTime: ["CurrentDateTime", "InterviewStartTime"],
			String: ["CurrentRecord", "CurrentStage", "FaultMessage", "InterviewGuid"]
		}
	},
	{
		value: "$Organization",
		label: "Running Org",
		icon: "utility:company",
		fields: {
			Number: ["Latitude", "Longitude"],
			Picklist: ["GeocodeAccuracy", "UiSkin"],
			String: [
				"Address",
				"City",
				"Country",
				"Division",
				"Fax",
				"GoogleAppsDomain",
				"Id",
				"Name",
				"Phone",
				"PostalCode",
				"State",
				"Street"
			]
		}
	},
	{
		value: "$User",
		label: "Running User",
		icon: "utility:user",
		fields: {
			Boolean: ["IsActive"],
			Number: ["Latitude", "Longitude"],
			Picklist: [
				"EndDay",
				"GeocodeAccuracy",
				"LanguageLocaleKey",
				"LocaleSidKey",
				"StartDay",
				"TimeZoneSidKey",
				"UserType"
			],
			String: [
				"Address",
				"Alias",
				"City",
				"CommunityNickname",
				"CompanyName",
				"ContactId",
				"Country",
				"Department",
				"Division",
				"Email",
				"EmployeeNumber",
				"Extension",
				"Fax",
				"FederationIdentifier",
				"FirstName",
				"Id",
				"LastName",
				"ManagerId",
				"MobilePhone",
				"Phone",
				"PostalCode",
				"ProfileId",
				"Signature",
				"State",
				"Street",
				"Title",
				"UITheme",
				"UIThemeDisplayed",
				"Username",
				"UserRoleId"
			]
		}
	},
	{
		value: "$Profile",
		label: "Running User Profile",
		icon: "utility:user_role",
		fields: {
			Boolean: ["ManageUsers"],
			DateTime: ["CreatedDate", "LastModifiedDate"],
			Picklist: ["UsageType", "UserType"],
			String: ["CreatedById", "Description", "Id", "LastModifiedById", "Name"]
		}
	},
	{
		value: "$UserRole",
		label: "Running User Role",
		icon: "utility:user_role",
		fields: {
			Boolean: ["MayForecastManagerShare"],
			DateTime: ["LastModifiedDate"],
			Picklist: [
				"CaseAccessForAccountOwner",
				"ContactAccessForAccountOwner",
				"OpportunityAccessForAccountOwner",
				"PortalRole",
				"PortalType"
			],
			String: ["DeveloperName", "Id", "LastModifiedById", "Name", "RollupDescription"]
		}
	},
	{
		value: "$System",
		label: "System",
		icon: "utility:system_and_global_variable",
		fields: { DateTime: ["OriginDateTime"] }
	}
];

// Built once, since canDrill checks $Api's ~140 fields on every keystroke
const GLOBAL_ENTRIES = GLOBAL_VARIABLES.map((global) => [global.value, initGlobal(global)]);
const GLOBALS_BY_VALUE = new Map(GLOBAL_ENTRIES);
// Scopes walk the flow's connectors, so each builder context gets one per element, not one per keystroke
const SCOPES = new WeakMap();
// Each target's listed values as a set, since every menu item checks them, ex: thousands of objects
const LISTED_VALUES = new WeakMap();

// Starts every global constant Flow Builder saves, ex: `$GlobalConstant.True`
export const GLOBAL_CONSTANT_PREFIX = "$GlobalConstant.";
// Flow Builder's global constants, each with the text a SOQL query definition saves in its place
export const GLOBAL_CONSTANTS = [
	{ value: `${GLOBAL_CONSTANT_PREFIX}False`, label: "False", dataType: "Boolean", text: "false" },
	{ value: `${GLOBAL_CONSTANT_PREFIX}True`, label: "True", dataType: "Boolean", text: "true" },
	{ value: `${GLOBAL_CONSTANT_PREFIX}EmptyString`, label: "Blank Value (Empty String)", dataType: "String", text: "" }
];

/**
 * @description Builds the top-level menu: each resource that fits the target input, or contains one that does.
 * @param {Object} context `{ builderContext, automaticOutputVariables, objectLabels }`
 * @param {Object} target The input being configured: `{ acceptsRecords, dataType, isCollection, isPicklistOnly,
 * objectType, picklistValues }`. Null includes everything; a record target without `isCollection` takes either.
 * @returns {Array} Sections of `{ label, items, hasDivider }`, in Flow Builder's order
 */
export function getRootSections(context, target) {
	const picklistItems = (target?.picklistValues ?? []).map(initPicklistItem);
	const picklist = initSection("Picklist Values", picklistItems, false);
	// A picklist-only target skips building the resources it would discard
	const sections = target?.isPicklistOnly ? [picklist] : [picklist, ...initResourceSections(context)];
	return applyTarget(sections, target, context);
}

/**
 * @description Builds the menu for drilling into an item: a record's fields, an action's outputs, or a global
 * variable's fields.
 * @param {Object} item The item to drill into
 * @param {Object} context `{ builderContext, automaticOutputVariables, objectLabels }`
 * @param {Object} target The input being configured. Null includes everything.
 * @param {Function} describeObject Resolves an object's describe, given its API name
 * @returns {Promise<Array>} Sections of `{ label, items }`
 */
export async function getChildSections(item, context, target, describeObject) {
	const loaders = {
		[DRILL_GLOBAL]: getGlobalSections,
		[DRILL_OUTPUTS]: getOutputSections,
		[DRILL_RECORD]: getRecordSections
	};
	// Flow can't reference a collection's fields, so a collection has nothing to drill into, even when typed
	const loader = item?.isCollection ? null : loaders[item?.drillType];
	const sections = loader ? await loader(item, context, describeObject) : [];
	return applyTarget(sections, target, context);
}

/**
 * @description Narrows a menu to items whose label or value contains the search term.
 * @param {Array} sections The menu to filter
 * @param {String} searchTerm Case-insensitive text to look for
 * @returns {Array} The matching sections, without any that end up empty
 */
export function filterSections(sections, searchTerm) {
	const term = searchTerm?.trim()?.toLowerCase() ?? "";
	return sections.map((section) => filterSection(section, term)).filter((section) => section.items.length);
}

/**
 * @description Finds the item for a reference, walking through each step of a drilled path.
 * @param {String} path A reference, without merge field braces, ex: `accountVar.Owner.Email`
 * @param {Object} context `{ builderContext, automaticOutputVariables, objectLabels }`
 * @param {Function} describeObject Resolves an object's describe, given its API name
 * @returns {Promise<Object>} The matching item, or null if the reference doesn't exist
 */
export async function resolveItem(path, context, describeObject) {
	const segments = path?.split(".") ?? [];
	const rootSections = getRootSections(context, null);
	let step = { item: null, sections: rootSections, value: "" };
	for (const segment of segments) {
		// Each step searches the menu the step before it drilled into, so the steps run in order
		// eslint-disable-next-line no-await-in-loop
		step = await resolveStep(step, segment, path, context, describeObject);
	}
	return step.item?.value === path ? step.item : null;
}

/**
 * @description Reads a boolean literal as the global constant Flow Builder saves it as, ex: `true` or "TRUE" as
 * `$GlobalConstant.True`.
 * @param {*} value A literal value, or a boolean global constant
 * @returns {String} `$GlobalConstant.True` or `$GlobalConstant.False`, or null if the value isn't a boolean
 */
export function toBooleanConstant(value) {
	const text = String(value).trim().toLowerCase();
	const matches = (constant) => [constant.label, constant.value].some((name) => name.toLowerCase() === text);
	const constant = GLOBAL_CONSTANTS.find((candidate) => candidate.dataType === "Boolean" && matches(candidate));
	return constant?.value ?? null;
}

/**
 * @description Reads the picker's text: a partial or complete merge field, or a plain search term.
 * @param {String} text The text in the picker's input
 * @returns {Object} `{ isReference, isComplete, path, parentPath, searchTerm }`, where `path` has no merge field
 * braces, and a reference's last segment is its search term, ex: `{!accountVar.Na` searches `accountVar` for `Na`
 */
export function parseInput(text) {
	const trimmed = text?.trim() ?? "";
	const isReference = trimmed.startsWith("{!");
	const isComplete = isReference && trimmed.endsWith("}");
	const body = isReference ? trimmed.slice(2) : trimmed;
	const path = isComplete ? body.slice(0, -1) : body;
	// Plain text searches the top of the menu for all of it, dots included
	const segments = isReference ? splitPath(path) : { parentPath: "", searchTerm: path };
	return { isReference, isComplete, path, ...segments };
}

/**
 * @description Reads typed text as a dotted path through a host's own options, like `parseInput` reads a merge field,
 * ex: `Account.Ow` searches `Account` for `Ow`
 * @param {String} text The text in the picker's input
 * @returns {Object} `{ isReference, isComplete, path, parentPath, searchTerm }`; a path ending in a dot is unfinished
 */
export function parsePath(text) {
	const path = text?.trim() ?? "";
	const hasPath = path !== "";
	const isComplete = hasPath && !path.endsWith(".");
	const segments = splitPath(path);
	return { isReference: hasPath, isComplete, path, ...segments };
}

/**
 * @description Extends a parent's path by one step.
 * @param {Object} parent The drilled-into item or option, or null at the top
 * @param {String} name The step's API name
 * @param {String} label The step's label
 * @returns {Object} `{ value, pathLabel, trailLabels }`, ex: `Account.Name`, `Account ID > Account Name`, and the
 * parent's `trailLabels`, if any, then this step's label
 */
export function joinPath(parent, name, label) {
	const value = parent ? `${parent.value}.${name}` : name;
	const pathLabel = parent ? `${parent.pathLabel} > ${label}` : label;
	const trailLabels = [...(parent?.trailLabels ?? []), label];
	return { value, pathLabel, trailLabels };
}

/**
 * @description Orders items alphabetically by label, ignoring case.
 * @param {Object} first An item or field
 * @param {Object} second Another item or field
 * @returns {Number} The sort order
 */
export function compareLabels(first, second) {
	return LABEL_COLLATOR.compare(first.label, second.label);
}

/**
 * @description Whether the target input accepts the item.
 * @param {Object} item The item to evaluate
 * @param {Object} target The input being configured. Null accepts everything.
 * @returns {Boolean} True if the item can be selected
 */
export function isAssignable(item, target) {
	const isRecordTarget = target?.dataType === SOBJECT;
	const matchesObject = !target?.objectType || item.objectType === target.objectType;
	const matchesShape = target?.isCollection == null || item.isCollection === target.isCollection;
	const matchesRecord = item.dataType === SOBJECT && matchesShape && matchesObject;
	// A collection input that accepts records takes record collections of its object, if any, for their IDs
	const isRecordCollection = item.dataType === SOBJECT && item.isCollection === true;
	const matchesRecordIds = Boolean(target?.acceptsRecords) && isRecordCollection && matchesObject;
	const isScalar = Boolean(item.dataType) && ![SOBJECT, "Apex"].includes(item.dataType);
	const types = COMPATIBLE_TYPES[target?.dataType] ?? [target?.dataType];
	const matchesScalarShape = Boolean(item.isCollection) === Boolean(target?.isCollection);
	// The host lists values its input takes, ex: date literals for a Date input; typing mustn't reach unlisted values
	// of a picklist-only target
	const isListed =
		Boolean(item.isLiteral) &&
		Boolean(target?.picklistValues) &&
		toListedValues(target.picklistValues).has(item.value);
	const matchesScalar =
		(isScalar && matchesScalarShape && types.includes(item.dataType)) || matchesRecordIds || isListed;
	const matchesMode = !target?.isPicklistOnly || isListed;
	return !target || (matchesMode && (isRecordTarget ? matchesRecord : matchesScalar));
}

/**
 * @description Finds the item with the given value.
 * @param {Array} sections The sections to search
 * @param {String} value The value to find
 * @returns {Object} The matching item, if any
 */
export function findItem(sections, value) {
	return sections.flatMap((section) => section.items).find((item) => item.value === value);
}

/**
 * @description Wraps items in a section, sorted by label unless Flow Builder uses a fixed order.
 * @param {String} label The section's label
 * @param {Array} items The section's items
 * @param {Boolean} isSorted Whether to sort the items by label
 * @returns {Object} `{ label, items }`, with a unique key on each item
 */
export function initSection(label, items, isSorted = true) {
	const ordered = isSorted ? [...items].sort(compareLabels) : items;
	return { label, items: ordered.map((item) => ({ ...item, key: `${label}:${item.value}` })) };
}

// **** PRIVATE **** //
/**
 * @description Marks each item as selectable and/or drillable for the target, dropping items that are neither.
 * @param {Array} sections The sections to evaluate
 * @param {Object} target The input being configured. Null includes everything.
 * @param {Object} context Used to look up action outputs
 * @returns {Array} The sections with at least one remaining item
 */
function applyTarget(sections, target, context) {
	return sections
		.map((section) => applyTargetToSection(section, target, context))
		.filter((section) => section.items.length);
}

/**
 * @description Marks each of a section's items as selectable and/or drillable for the target, dropping items that
 * are neither
 * @param {Object} section The section to evaluate
 * @param {Object} target The input being configured. Null includes everything.
 * @param {Object} context Used to look up action outputs
 * @returns {Object} The section, with its remaining items
 */
function applyTargetToSection(section, target, context) {
	const items = section.items
		.map((item) => ({
			...item,
			isSelectable: isAssignable(item, target),
			isDrillable: canDrill(item, target, context)
		}))
		.filter((item) => item.isSelectable || item.isDrillable);
	return { ...section, items };
}

/**
 * @description The values a target lists, as a set, built once per list
 * @param {Array} picklistValues The target's `{ value }` options
 * @returns {Set} The values
 */
function toListedValues(picklistValues) {
	return LISTED_VALUES.get(picklistValues) ?? cacheListedValues(picklistValues);
}

/**
 * @description Builds the values a target lists, as a set, and keeps it for the target's other items
 * @param {Array} picklistValues The target's `{ value }` options
 * @returns {Set} The values
 */
function cacheListedValues(picklistValues) {
	const values = picklistValues.map(({ value }) => value);
	const listedValues = new Set(values);
	LISTED_VALUES.set(picklistValues, listedValues);
	return listedValues;
}

/**
 * @description Whether an item could contain something the target accepts.
 * @param {Object} item The item to evaluate
 * @param {Object} target The input being configured
 * @param {Object} context Used to look up action outputs
 * @returns {Boolean} True if drilling into the item could find a match
 */
function canDrill(item, target, context) {
	const isRecordTarget = target?.dataType === SOBJECT;
	const checks = {
		[DRILL_GLOBAL]: () => GLOBALS_BY_VALUE.get(item.value).items.some((field) => isAssignable(field, target)),
		[DRILL_OUTPUTS]: () =>
			initOutputItems(item, context).some(
				(output) => isAssignable(output, target) || canDrill(output, target, context)
			),
		// A record's fields are single values, so they can't fill a collection input
		[DRILL_RECORD]: () => !item.isCollection && !isRecordTarget && !target?.isCollection
	};
	return checks[item.drillType]?.() ?? false;
}

/**
 * @description Lists a global variable's fields.
 * @param {Object} item The global variable's item
 * @returns {Array} One section, labeled for the global variable
 */
function getGlobalSections(item) {
	const global = GLOBALS_BY_VALUE.get(item.value);
	return [initSection(global.label, global.items, false)];
}

/**
 * @description Lists an action's automatically stored outputs.
 * @param {Object} item The action's item
 * @param {Object} context Used to look up action outputs
 * @returns {Array} One "Outputs" section
 */
function getOutputSections(item, context) {
	const outputs = initOutputItems(item, context);
	return [initSection("Outputs", outputs, false)];
}

/**
 * @description Lists a record's fields; an object that can't be described (deleted, or no access) has none
 * @param {Object} item The record's item
 * @param {Object} context Unused; matches the other loaders' signature
 * @param {Function} describeObject Resolves an object's describe, given its API name
 * @returns {Promise<Array>} "Relationship Fields" and "Record Fields" sections
 */
async function getRecordSections(item, context, describeObject) {
	const describe = await describeObject(item.objectType).catch(() => null);
	const fields = Object.values(describe?.fields ?? {});
	return initRecordSections(fields, item);
}

/**
 * @description Lists lookups first, as drillable relationships and then as Ids, then the other fields by type and
 * label, matching Flow Builder's order
 * @param {Array} fields The object's field describes
 * @param {Object} item The record's item
 * @returns {Array} "Relationship Fields" and "Record Fields" sections
 */
function initRecordSections(fields, item) {
	const isLookup = (field) => field.relationshipName && field.referenceToInfos?.length;
	const lookups = fields.filter(isLookup).sort(compareLabels);
	// compareTypes already breaks ties by label, so the other fields need no label sort first
	const others = fields.filter((field) => !isLookup(field));
	const relationships = lookups.map((field) => initRelationshipItem(field, item));
	const lookupIds = lookups.map((field) => initFieldItem(field, item));
	const recordFields = others.map((field) => initFieldItem(field, item)).sort(compareTypes);
	return [
		initSection("Relationship Fields", [...relationships, ...lookupIds], false),
		initSection("Record Fields", recordFields, false)
	];
}

/**
 * @description Builds an item for each action with automatically stored outputs.
 * @param {Object} builderContext The CPE's builder context
 * @param {Object} context Used to look up action outputs
 * @param {Object} scope Which elements can run before the one being edited
 * @returns {Array} The action items
 */
function initActionItems(builderContext, context, scope) {
	const hasOutputs = (action) => action.storeOutputAutomatically && context?.automaticOutputVariables?.[action.name];
	return (builderContext.actionCalls ?? [])
		.filter((action) => hasOutputs(action) && scope.isUpstream(action.name))
		.map((action) =>
			initItem({
				value: action.name,
				label: `Outputs from ${action.label}`,
				icon: "utility:fallback",
				drillType: DRILL_OUTPUTS
			})
		);
}

/**
 * @description Builds a global constant's item, without the text only SOQL query definitions save.
 * @param {Object} constant The global constant's definition
 * @returns {Object} The global constant's item
 */
function initConstantItem(constant) {
	return initItem({ value: constant.value, label: constant.label, dataType: constant.dataType });
}

/**
 * @description Builds an item for an object field.
 * @param {Object} field The field's describe
 * @param {Object} parent The record the field belongs to
 * @returns {Object} The field's item
 */
function initFieldItem(field, parent) {
	const dataType = FLOW_TYPES_BY_FIELD_TYPE[field.dataType] ?? "String";
	const { value, pathLabel } = joinPath(parent, field.apiName, field.label);
	return initItem({ value, label: field.label, pathLabel, dataType });
}

/**
 * @description Builds the item for each Collection Filter element: a collection like the one it filters. Collection
 * Sort elements sort in place, so they add no resource.
 * @param {Object} builderContext The CPE's builder context
 * @param {Array} collections Items the filters may filter
 * @param {Object} context Used to look up action outputs and object labels
 * @param {Object} scope Which filters can run before the element being edited
 * @returns {Array} The filter items
 */
function initFilterItems(builderContext, collections, context, scope) {
	const filters = (builderContext.collectionProcessors ?? []).filter(
		(processor) => processor.elementSubtype === "FilterCollectionProcessor"
	);
	// shortcut: a filter of a filter resolves only when listed after it; resolve recursively if flows misorder them
	const items = filters.reduce((filtered, filter) => {
		const source = findCollection(filter.collectionReference, [...collections, ...filtered], context);
		return [...filtered, initFilterItem(filter, source, context)];
	}, []);
	return items.filter((item) => scope.isUpstream(item.value));
}

/**
 * @description Builds a Collection Filter element's item, labeled like Get Records'.
 * @param {Object} filter The Collection Filter element
 * @param {Object} source The item for the collection it filters, if known
 * @param {Object} context Supplies the object's labels, once known
 * @returns {Object} The filter's item
 */
function initFilterItem(filter, source, context) {
	const isRecord = source?.dataType === SOBJECT;
	const objectLabel = context?.objectLabels?.[source?.objectType]?.labelPlural ?? source?.objectType;
	return initItem({
		value: filter.name,
		label: isRecord ? `${objectLabel} from ${filter.label}` : filter.label,
		dataType: source?.dataType,
		objectType: source?.objectType,
		isCollection: true
	});
}

/**
 * @description Builds a global variable's fields as items.
 * @param {Object} global The global variable's definition
 * @returns {Object} `{ label, items }`
 */
function initGlobal(global) {
	const parent = initGlobalItem(global);
	const items = Object.entries(global.fields).flatMap(([dataType, names]) =>
		initGlobalFields(parent, dataType, names)
	);
	return { label: global.label, items };
}

/**
 * @description Builds a global variable's fields of one data type as items.
 * @param {Object} parent The global variable's item
 * @param {String} dataType The fields' Flow data type
 * @param {Array} names The fields' API names
 * @returns {Array} The field items
 */
function initGlobalFields(parent, dataType, names) {
	return names.map((name) => {
		const { value, pathLabel } = joinPath(parent, name, name);
		return initItem({ value, label: name, pathLabel, dataType });
	});
}

/**
 * @description Builds a global variable's item.
 * @param {Object} global The global variable's definition
 * @returns {Object} The global variable's item
 */
function initGlobalItem(global) {
	return initItem({
		value: global.value,
		label: global.label,
		pathLabel: global.value,
		icon: global.icon,
		drillType: DRILL_GLOBAL
	});
}

/**
 * @description Applies defaults to an item, deriving its icon and drill-down from its data type.
 * @param {Object} properties The item's properties
 * @returns {Object} The item
 */
function initItem(properties) {
	const isRecord = properties.dataType === SOBJECT;
	const recordIcon = properties.isCollection ? ICON_RECORD_COLLECTION : ICON_RECORD;
	const typeIcon = TYPE_ICONS[properties.dataType] ?? "utility:text";
	const icon = isRecord ? recordIcon : typeIcon;
	const drillType = isRecord ? DRILL_RECORD : null;
	return { icon, isCollection: false, isLiteral: false, drillType, pathLabel: properties.label, ...properties };
}

/**
 * @description Builds the "Current Item from Loop" item for each loop that stores its current item automatically.
 * @param {Object} builderContext The CPE's builder context
 * @param {Array} collections Items the loops may iterate over
 * @param {Object} context Used to look up action outputs
 * @param {Object} scope Which loops contain the element being edited
 * @returns {Array} The loop items
 */
function initLoopItems(builderContext, collections, context, scope) {
	return (builderContext.loops ?? [])
		.filter((loop) => !loop.assignNextValueToReference && scope.isInLoop(loop))
		.map((loop) => {
			const collection = findCollection(loop.collectionReference, collections, context);
			return initItem({
				value: loop.name,
				label: `Current Item from Loop ${loop.label}`,
				dataType: collection?.dataType,
				objectType: collection?.objectType
			});
		});
}

/**
 * @description Builds the item for each Get Records element that stores its output automatically.
 * @param {Object} builderContext The CPE's builder context
 * @param {Object} context Supplies the objects' labels, once known
 * @param {Object} scope Which Get Records elements can run before the element being edited
 * @returns {Array} The lookup items
 */
function initLookupItems(builderContext, context, scope) {
	return (builderContext.recordLookups ?? [])
		.filter((lookup) => lookup.storeOutputAutomatically && scope.isUpstream(lookup.name))
		.map((lookup) => initLookupItem(lookup, context));
}

/**
 * @description Builds the item for a Get Records element that stores its output automatically.
 * @param {Object} lookup The Get Records element
 * @param {Object} context Supplies the object's labels, once known
 * @returns {Object} The lookup's item
 */
function initLookupItem(lookup, context) {
	const isCollection = !lookup.getFirstRecordOnly;
	const labels = context?.objectLabels?.[lookup.object];
	const objectLabel = (isCollection ? labels?.labelPlural : labels?.label) ?? lookup.object;
	return initItem({
		value: lookup.name,
		label: `${objectLabel} from ${lookup.label}`,
		dataType: SOBJECT,
		objectType: lookup.object,
		isCollection
	});
}

/**
 * @description Builds the items for an action's outputs, records first.
 * @param {Object} action The action's item
 * @param {Object} context Used to look up action outputs
 * @returns {Array} The output items
 */
function initOutputItems(action, context) {
	const outputs = context?.automaticOutputVariables?.[action.value] ?? [];
	return outputs
		.map((output) => initOutputItem(action, output))
		.sort(
			(first, second) =>
				Number(second.dataType === SOBJECT) - Number(first.dataType === SOBJECT) || compareLabels(first, second)
		);
}

/**
 * @description Builds the item for one of an action's outputs.
 * @param {Object} action The action's item
 * @param {Object} output The output, from `automaticOutputVariables`
 * @returns {Object} The output's item
 */
function initOutputItem(action, output) {
	const dataType = FLOW_TYPES_BY_OUTPUT_TYPE[output.dataType] ?? "String";
	const label = output.label ?? output.name;
	const { value, pathLabel } = joinPath(action, output.name, label);
	return initItem({
		value,
		label,
		pathLabel,
		dataType,
		objectType: output.sobjectType,
		isCollection: output.maxOccurs > 1
	});
}

/**
 * @description Builds a literal item for a picklist value.
 * @param {Object} picklistValue `{ label, value }`, optionally with a `description` and `icon`
 * @returns {Object} The picklist value's item
 */
function initPicklistItem(picklistValue) {
	return initItem({
		icon: "utility:picklist_type",
		...picklistValue,
		dataType: "String",
		isLiteral: true
	});
}

/**
 * @description Builds the item for a lookup relationship, which drills into the related record.
 * @param {Object} field The lookup field's describe
 * @param {Object} parent The record the field belongs to
 * @returns {Object} The relationship's item
 */
function initRelationshipItem(field, parent) {
	const { value, pathLabel } = joinPath(parent, field.relationshipName, field.label);
	return initItem({
		value,
		label: field.label,
		pathLabel,
		dataType: SOBJECT,
		// shortcut: polymorphic lookups (ex: Owner on Case) drill into their first type; list each type if users ask
		objectType: field.referenceToInfos[0].apiName
	});
}

/**
 * @description Builds the menu's resource sections: every resource in the flow, plus global constants and variables.
 * @param {Object} context `{ builderContext, automaticOutputVariables, objectLabels }`
 * @returns {Array} Sections of `{ label, items, hasDivider }`, in Flow Builder's order
 */
function initResourceSections(context) {
	const builderContext = context?.builderContext ?? {};
	const scope = getScope(builderContext, context?.elementName);
	const variables = (builderContext.variables ?? []).map(initVariableItem);
	const lookups = initLookupItems(builderContext, context, scope);
	const filters = initFilterItems(builderContext, [...variables, ...lookups], context, scope);
	const loops = initLoopItems(builderContext, [...variables, ...lookups, ...filters], context, scope);
	const triggers = initTriggerItems(builderContext, context);
	const quickResources = initSection("Quick Resources", [...triggers, ...loops], false);
	const actions = initActionItems(builderContext, context, scope);
	const choices = (builderContext.choices ?? []).map(initTypedItem);
	const constants = (builderContext.constants ?? []).map(initTypedItem);
	const formulas = (builderContext.formulas ?? []).map(initTypedItem);
	const records = variables.filter((item) => item.dataType === SOBJECT);
	const recordCollections = records.filter((item) => item.isCollection);
	const recordVariables = records.filter((item) => !item.isCollection);
	const screenComponents = initScreenItems(builderContext, scope);
	const simpleVariables = variables.filter((item) => item.dataType !== SOBJECT);
	const stages = (builderContext.stages ?? []).map(initStageItem);
	const textTemplates = (builderContext.textTemplates ?? []).map(initTextTemplateItem);
	const globalConstants = GLOBAL_CONSTANTS.map(initConstantItem);
	const globalVariables = GLOBAL_VARIABLES.map(initGlobalItem);
	return [
		// Flow Builder divides quick resources from the rest of the menu
		{ ...quickResources, hasDivider: true },
		initSection("Action", actions),
		initSection("Collection Filter", filters),
		initSection("Get Records", lookups),
		initSection("Choices", choices),
		initSection("Constants", constants),
		initSection("Formulas", formulas),
		initSection("Record Collections", recordCollections),
		initSection("Record Variables", recordVariables),
		initSection("Screen Components", screenComponents),
		initSection("Simple Variables", simpleVariables),
		initSection("Stages", stages),
		initSection("Text Templates", textTemplates),
		initSection("Global Constants", globalConstants, false),
		initSection("Global Variables", globalVariables, false)
	];
}

/**
 * @description Builds the items for screen components that store a value, including those nested in sections.
 * @param {Object} builderContext The CPE's builder context
 * @param {Object} scope Which screens can run before the element being edited
 * @returns {Array} The screen component items
 */
function initScreenItems(builderContext, scope) {
	const flattenFields = (fields) => fields.flatMap((field) => [field, ...flattenFields(field.fields ?? [])]);
	const screens = (builderContext.screens ?? []).filter((screen) => scope.isUpstream(screen.name));
	const fields = screens.flatMap((screen) => flattenFields(screen.fields ?? []));
	return fields.filter((field) => field.dataType).map(initTypedItem);
}

/**
 * @description Builds a stage's item.
 * @param {Object} stage The stage
 * @returns {Object} The stage's item
 */
function initStageItem(stage) {
	return initItem({ value: stage.name, label: stage.label, dataType: "String", icon: "utility:stage" });
}

/**
 * @description Builds a text template's item.
 * @param {Object} template The text template
 * @returns {Object} The text template's item
 */
function initTextTemplateItem(template) {
	return initItem({ value: template.name, label: template.name, dataType: "String", icon: "utility:text_template" });
}

/**
 * @description Builds an item for a named resource of a given type.
 * @param {Object} resource The resource's `{ name, dataType }`: its API name and Flow data type
 * @returns {Object} The resource's item
 */
function initTypedItem({ name, dataType }) {
	return initItem({ value: name, label: name, dataType });
}

/**
 * @description Builds a variable's item.
 * @param {Object} variable The variable
 * @returns {Object} The variable's item
 */
function initVariableItem(variable) {
	const isCollection = Boolean(variable.isCollection);
	return initItem({
		value: variable.name,
		label: variable.name,
		dataType: variable.dataType,
		objectType: variable.objectType,
		isCollection
	});
}

/**
 * @description Splits a dotted path at its last dot, ex: `accountVar.Na` into `accountVar` and `Na`.
 * @param {String} path The path
 * @returns {Object} `{ parentPath, searchTerm }`, where a path without a dot has no parent and is all search term
 */
function splitPath(path) {
	const lastDot = path.lastIndexOf(".");
	const parentEnd = Math.max(lastDot, 0);
	return { parentPath: path.slice(0, parentEnd), searchTerm: path.slice(lastDot + 1) };
}

/**
 * @description Resolves one more segment of a reference, drilling into the item it matches
 * @param {Object} step `{ item, sections, value }`: the last item matched, the menu to search, and the path so far
 * @param {String} segment The next segment, ex: `Owner`
 * @param {String} path The whole reference
 * @param {Object} context `{ builderContext, automaticOutputVariables, objectLabels }`
 * @param {Function} describeObject Resolves an object's describe, given its API name
 * @returns {Promise<Object>} The step after this segment
 */
async function resolveStep(step, segment, path, context, describeObject) {
	const value = step.value ? `${step.value}.${segment}` : segment;
	const match = findItem(step.sections, value);
	// The last item's children aren't needed, so its object isn't described
	const isParent = Boolean(match) && value !== path;
	const sections = isParent ? await getChildSections(match, context, null, describeObject) : step.sections;
	return { item: match ?? step.item, sections, value };
}

/**
 * @description Whether an item's label or value contains the search term.
 * @param {Object} item The item to evaluate
 * @param {String} term Lowercase search term
 * @returns {Boolean} True if the item matches
 */
function matchesSearch(item, term) {
	return `${item.label}\n${item.value}\n${item.drillValue ?? ""}`.toLowerCase().includes(term);
}

/**
 * @description Narrows a section to items whose label or value contains the search term.
 * @param {Object} section The section to filter
 * @param {String} term Lowercase search term
 * @returns {Object} The section, with only its matching items
 */
function filterSection(section, term) {
	const items = section.items.filter((item) => matchesSearch(item, term));
	return { ...section, items };
}

/**
 * @description Finds the collection a reference names: a known item, or else an action output.
 * @param {String} reference The collection's reference, ex: `Get_Accounts`
 * @param {Array} collections Items the reference may name
 * @param {Object} context Used to look up action outputs
 * @returns {Object} The collection's item, if found
 */
function findCollection(reference, collections, context) {
	return collections.find((item) => item.value === reference) ?? resolveOutput(reference, context);
}

/**
 * @description Finds the action output that a reference like `Action_Name.outputName` points to.
 * @param {String} reference The reference to resolve
 * @param {Object} context Used to look up action outputs
 * @returns {Object} The output's item, if any
 */
function resolveOutput(reference, context) {
	const [actionName] = reference?.split(".") ?? [];
	const action = initItem({ value: actionName, label: actionName });
	return initOutputItems(action, context).find((output) => output.value === reference);
}

/**
 * @description Finds every element that can run before the target, by walking its connectors backwards.
 * @param {Array} elements Every element in the flow
 * @param {String} target The element's API name
 * @returns {Set} The API names of elements that lead to the target; includes the target if it's in a loop
 */
function findSources(elements, target) {
	const sourcesByTarget = mapSourcesByTarget(elements);
	const getSources = (name) => sourcesByTarget.get(name) ?? [];
	const firstSources = getSources(target);
	return findReachableNames(firstSources, getSources);
}

/**
 * @description Indexes the flow's connectors backwards, so a walk can follow them from an element to its sources
 * @param {Array} elements Every element in the flow
 * @returns {Map} The API names of the elements that connect to each element, by its API name
 */
function mapSourcesByTarget(elements) {
	const sourcesByTarget = new Map();
	elements.forEach((element) => indexSources(sourcesByTarget, element));
	return sourcesByTarget;
}

/**
 * @description Records an element as a source of each element it connects to
 * @param {Map} sourcesByTarget The sources found so far, by their target's API name
 * @param {Object} element A flow element
 */
function indexSources(sourcesByTarget, element) {
	getTargets(element).forEach((targetName) => {
		const sources = sourcesByTarget.get(targetName) ?? [];
		sourcesByTarget.set(targetName, [...sources, element.name]);
	});
}

/**
 * @description Finds the elements in a loop's "For Each" path.
 * @param {Map} elementsByName Every element in the flow, by API name
 * @param {Object} loop The loop
 * @returns {Set} The API names of elements that run once per item
 */
function findLoopBody(elementsByName, loop) {
	const firstTargets = [loop.nextValueConnector?.targetReference].filter(Boolean);
	const getNext = (name) => {
		const element = elementsByName.get(name) ?? {};
		// Reaching the loop again ends an iteration
		return name === loop.name ? [] : getTargets(element);
	};
	const body = findReachableNames(firstTargets, getNext);
	body.delete(loop.name);
	return body;
}

/**
 * @description Lists the elements an element connects to, through any of its paths.
 * @param {Object} element A flow element
 * @returns {Array} The API names of the connected elements
 */
function getTargets(element) {
	const connectors = [
		element.connector,
		element.defaultConnector,
		element.faultConnector,
		element.nextValueConnector,
		element.noMoreValuesConnector,
		...(element.rules ?? []).map((rule) => rule.connector),
		...(element.scheduledPaths ?? []).map((path) => path.connector),
		...(element.waitEvents ?? []).map((event) => event.connector)
	];
	return connectors.map((connector) => connector?.targetReference).filter(Boolean);
}

/**
 * @description Collects every element reachable from the first ones, following one step at a time.
 * @param {Array} firstNames The API names to start from
 * @param {Function} getNext Lists the API names one step on from an element
 * @returns {Set} The API names reached, including the first ones
 */
function findReachableNames(firstNames, getNext) {
	const reached = new Set(firstNames);
	const queue = [...reached];
	// An index, not shift(), keeps the walk linear in large flows
	for (let index = 0; index < queue.length; index++) {
		visitElement(queue[index], getNext, reached, queue);
	}
	return reached;
}

/**
 * @description Takes one step on from an element, queueing the API names the walk hasn't reached yet
 * @param {String} name The element's API name
 * @param {Function} getNext Lists the API names one step on from an element
 * @param {Set} reached The API names reached so far
 * @param {Array} queue The API names still to step on from
 */
function visitElement(name, getNext, reached, queue) {
	const unseen = getNext(name).filter((nextName) => !reached.has(nextName));
	unseen.forEach((nextName) => reached.add(nextName));
	queue.push(...unseen);
}

/**
 * @description Works out which elements' outputs are available to the element being edited, like Flow Builder: only
 * those that can run before it, and loop items only inside the loop. Unknown elements see everything.
 * @param {Object} builderContext The CPE's builder context
 * @param {String} elementName The API name of the element being edited
 * @returns {Object} `{ isUpstream(name), isInLoop(loop) }`
 */
function initScope(builderContext, elementName) {
	// Every list in the context, so new element types are walked too; resources like variables have no connectors
	const lists = Object.values(builderContext).filter(Array.isArray);
	const elements = [builderContext.start ?? {}, ...lists.flat()];
	const entries = elements.map((element) => [element.name, element]);
	const elementsByName = new Map(entries);
	const isKnown = Boolean(elementName) && elementsByName.has(elementName);
	const sources = isKnown ? findSources(elements, elementName) : null;
	const loops = sources ? (builderContext.loops ?? []) : [];
	const loopNames = findContainingLoopNames(loops, elementsByName, elementName);
	return {
		isInLoop: (loop) => !sources || loopNames.has(loop.name),
		isUpstream: (name) => !sources || sources.has(name)
	};
}

/**
 * @description Finds the loops whose "For Each" path contains an element
 * @param {Array} loops The flow's loops
 * @param {Map} elementsByName Every element in the flow, by API name
 * @param {String} elementName The element's API name
 * @returns {Set} The API names of the loops that contain the element
 */
function findContainingLoopNames(loops, elementsByName, elementName) {
	const containingLoops = loops.filter((loop) => findLoopBody(elementsByName, loop).has(elementName));
	const containingLoopNames = containingLoops.map((loop) => loop.name);
	return new Set(containingLoopNames);
}

/**
 * @description Reuses the scope already worked out for this builder context and element, since Flow Builder sends a
 * new builder context whenever the flow changes
 * @param {Object} builderContext The CPE's builder context
 * @param {String} elementName The API name of the element being edited
 * @returns {Object} `{ isUpstream(name), isInLoop(loop) }`
 */
function getScope(builderContext, elementName) {
	const scopes = SCOPES.get(builderContext) ?? new Map();
	if (!scopes.has(elementName)) {
		const scope = initScope(builderContext, elementName);
		scopes.set(elementName, scope);
		SCOPES.set(builderContext, scopes);
	}
	return scopes.get(elementName);
}

/**
 * @description Builds the items for a record-triggered flow's triggering record and, for updates, its prior values.
 * @param {Object} builderContext The CPE's builder context
 * @param {Object} context Supplies the object's label, once known
 * @returns {Array} The `$Record` and `$Record__Prior` items, if the flow has a triggering record
 */
function initTriggerItems(builderContext, context) {
	const start = builderContext.start ?? {};
	const objectLabel = context?.objectLabels?.[start.object]?.label ?? start.object;
	const hasPriorValues = ["CreateAndUpdate", "Update"].includes(start.recordTriggerType);
	const triggers = [
		{ value: "$Record", label: `Triggering ${objectLabel}` },
		{ value: "$Record__Prior", label: `Prior Values of Triggering ${objectLabel}` }
	];
	const count = hasPriorValues ? 2 : 1;
	const availableTriggers = start.object ? triggers.slice(0, count) : [];
	return availableTriggers.map((trigger) =>
		initItem({
			...trigger,
			pathLabel: trigger.value,
			dataType: SOBJECT,
			objectType: start.object
		})
	);
}

/**
 * @description Orders items by data type, then by label, like Flow Builder's field lists.
 * @param {Object} first An item
 * @param {Object} second Another item
 * @returns {Number} The sort order
 */
function compareTypes(first, second) {
	return TYPE_ORDER.indexOf(first.dataType) - TYPE_ORDER.indexOf(second.dataType) || compareLabels(first, second);
}
