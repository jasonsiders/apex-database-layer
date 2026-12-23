import { LightningElement, api } from "lwc";
import { getFieldOptions, resolveField } from "c/soqlFieldMenu";

/**
 * @description Picks a field of an object, or of a parent object through its relationships, ex: `Account.Owner.Name`,
 * in one searchable picker that drills into relationships like Flow Builder's resource menu. Fires `change` with
 * `{ value, field }` once a field is picked, and `{ value: null, field: null }` when it's cleared.
 */
export default class SoqlFieldPath extends LightningElement {
	/**
	 * @description `filterable` or `sortable` to offer only fields that can filter or sort
	 * @type {String}
	 */
	@api filter;
	/**
	 * @description The picker's label
	 * @type {String}
	 */
	@api label;
	/**
	 * @description The object the path starts from
	 * @type {String}
	 */
	@api objectApiName;
	/**
	 * @description The picked field's path, ex: `Account.Name`
	 * @type {String}
	 */
	@api value;
	/**
	 * @description Fields other rows store, ex: `["Name", "Account.*"]`, which aren't offered again
	 * @type {Array}
	 */
	@api storedFields;
	/**
	 * @description Marks the field required, ex: Sort By once a sort order is picked
	 * @type {Boolean}
	 */
	@api required = false;
	/**
	 * @description An error to show under the field, ex: from the editor's validation
	 * @type {String}
	 */
	@api errorMessage;

	/**
	 * @description Lists the options under a path, for the picker
	 * @param {String} parentPath The relationships drilled into
	 * @returns {Promise<Object>} `{ parent, sections }`
	 */
	_loadOptions = (parentPath) => getFieldOptions(this.objectApiName, parentPath, this.filter, this.storedFields);

	// **** HANDLERS **** //
	/**
	 * @description Fires `change` with the picked path and its field
	 * @param {CustomEvent} event Change on the picker
	 */
	async handleChange(event) {
		const value = event.detail.value;
		const field = await resolveField(this.objectApiName, value);
		this.dispatchEvent(new CustomEvent("change", { detail: { value, field } }));
	}
}
