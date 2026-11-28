import { getFieldOptions, loadFields, resolveField } from "c/soqlFieldMenu";
import getFields from "@salesforce/apex/InvocableSoql.getFields";
import FIELDS from "./data/fields.json";

jest.mock("@salesforce/apex/InvocableSoql.getFields", () => ({ default: jest.fn() }), { virtual: true });

function values(sections, key = "value") {
	return sections.flatMap((section) => section.items).map((item) => item[key]);
}

beforeEach(() => {
	getFields.mockImplementation(({ objectApiName }) => Promise.resolve(FIELDS[objectApiName] ?? []));
});

afterEach(() => {
	jest.clearAllMocks();
});

describe("getFieldOptions", () => {
	it("offers All Fields at the top of each level, but not for filtering or sorting", async () => {
		const findAll = ({ sections }) =>
			sections.flatMap((section) => section.items).find((item) => item.value.endsWith("*"));
		const top = await getFieldOptions("Contact", "");
		const account = await getFieldOptions("Contact", "Account");
		const filterable = await getFieldOptions("Contact", "", "filterable");
		const sortable = await getFieldOptions("Contact", "Account", "sortable");

		expect(findAll(top)).toMatchObject({ value: "*", label: "All Fields", isSelectable: true });
		expect(top.sections[0].items.map((item) => item.value)).toEqual(["*"]);
		expect(findAll(account)).toMatchObject({ value: "Account.*", pathLabel: "Account ID > All Fields" });
		expect(findAll(filterable)).toBeUndefined();
		expect(findAll(sortable)).toBeUndefined();
	});

	it("offers only relationships on a level whose fields are all stored", async () => {
		const covered = await getFieldOptions("Contact", "", null, ["*"]);
		const parent = await getFieldOptions("Contact", "Account", null, ["*"]);

		expect(values(covered.sections)).toEqual(["AccountId"]);
		expect(covered.sections[1].items[0]).toMatchObject({ isDrillable: true, isSelectable: false });
		expect(values(parent.sections)).toContain("Account.*");
	});

	it("offers no field another row stores, while still drilling through a stored lookup", async () => {
		const storedFields = ["LastName", "AccountId", "Account.Name"];
		const top = await getFieldOptions("Contact", "", null, storedFields);
		const account = await getFieldOptions("Contact", "Account", null, storedFields);

		expect(values(top.sections)).not.toContain("LastName");
		expect(top.sections[1].items[0]).toMatchObject({ value: "AccountId", isDrillable: true, isSelectable: false });
		expect(values(account.sections)).not.toContain("Account.Name");
		expect(values(account.sections)).toContain("Account.OwnerId");
	});

	it("names fields that share a label by API name too, so each row can be told apart", async () => {
		const status = { label: "Status", type: "STRING", isFilterable: true, isSortable: true };
		getFields.mockResolvedValueOnce([
			{ ...status, apiName: "Status__c" },
			{ ...status, apiName: "Shipping_Status__c" },
			{ apiName: "Name", label: "Name", type: "STRING", isFilterable: true, isSortable: true }
		]);

		const { sections } = await getFieldOptions("Order", "");

		const descriptions = sections[2].items.map((item) => [item.value, item.description]);
		expect(descriptions).toEqual(
			expect.arrayContaining([
				["Status__c", "Status__c"],
				["Shipping_Status__c", "Shipping_Status__c"],
				["Name", undefined]
			])
		);
	});

	it("still offers All Fields on a level whose fields are each stored, since it also stores fields added later", async () => {
		const storedFields = [
			"Account.NumberOfEmployees",
			"Account.AnnualRevenue",
			"Account.Name",
			"Account.OwnerId",
			"Account.Id"
		];

		const account = await getFieldOptions("Contact", "Account", null, storedFields);

		expect(values(account.sections)).toContain("Account.*");
	});

	it("offers each lookup once, by its label, to select its ID or drill into its object", async () => {
		const { sections } = await getFieldOptions("Contact", "");
		const account = await getFieldOptions("Contact", "Account");

		expect(sections[1].items).toEqual([
			expect.objectContaining({
				value: "AccountId",
				drillValue: "Account",
				label: "Account ID",
				pathLabel: "Account ID",
				isSelectable: true,
				isDrillable: true
			})
		]);
		// One line per field, like Flow Builder, which doesn't list API names
		const fieldItems = [...sections, ...account.sections].flatMap((section) => section.items);
		const fieldDescriptions = fieldItems
			.filter((item) => !item.value.endsWith("*"))
			.map((item) => item.description);
		expect(fieldDescriptions.filter(Boolean)).toEqual([]);
		expect(account.parent).toEqual({ value: "Account", pathLabel: "Account ID", trailLabels: ["Account ID"] });
		expect(values(account.sections)).toContain("Account.OwnerId");
	});

	it("offers only sortable fields for sorting", async () => {
		const { sections } = await getFieldOptions("Contact", "", "sortable");

		expect(values(sections)).not.toContain("Interests__c");
		expect(values(sections)).toContain("Birthdate");
	});

	it("stops offering relationships at SOQL's limit of 6", async () => {
		const fifth = await getFieldOptions("Contact", "Account.Owner.Manager.Manager.Manager");
		const sixth = await getFieldOptions("Contact", "Account.Owner.Manager.Manager.Manager.Manager");
		const seventh = await getFieldOptions("Contact", "Account.Owner.Manager.Manager.Manager.Manager.Manager");

		expect(values(fifth.sections, "drillValue")).toContain("Account.Owner.Manager.Manager.Manager.Manager");
		expect(sixth.parent.pathLabel).toBe(
			"Account ID > Owner ID > Manager ID > Manager ID > Manager ID > Manager ID"
		);
		expect(values(sixth.sections)).toEqual(
			expect.arrayContaining(["Account.Owner.Manager.Manager.Manager.Manager.ManagerId"])
		);
		expect(sixth.sections.flatMap((section) => section.items).some((item) => item.isDrillable)).toBe(false);
		expect(seventh).toEqual({ parent: null, sections: [] });
	});

	it("offers nothing under a path that isn't a relationship", async () => {
		expect(await getFieldOptions("Contact", "Nope")).toEqual({ parent: null, sections: [] });
		expect(await getFieldOptions(null, "")).toEqual({ parent: null, sections: [] });
		getFields.mockImplementationOnce(() => Promise.reject(new Error("No access")));
		expect(values((await getFieldOptions("Secret__c", "")).sections)).toEqual([]);
	});
});

describe("resolveField", () => {
	it("follows relationships to a field, and returns null for unknown paths", async () => {
		expect(await resolveField("Contact", "Account.Owner.IsActive")).toMatchObject({ type: "BOOLEAN" });
		expect(await resolveField("Contact", "Nope.Name")).toBeNull();
		expect(await resolveField("Contact", null)).toBeNull();
	});
});

describe("loadFields", () => {
	it("describes each object once, and retries one that failed", async () => {
		getFields.mockImplementationOnce(() => Promise.reject(new Error("Unknown")));

		await expect(loadFields("Broken__c")).rejects.toThrow("Unknown");
		await loadFields("Broken__c");
		await loadFields("Broken__c");

		expect(getFields.mock.calls.filter(([args]) => args.objectApiName === "Broken__c")).toHaveLength(2);
	});
});
