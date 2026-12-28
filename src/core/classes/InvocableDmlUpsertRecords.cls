/** @description Lets flows upsert records via `DatabaseLayer.Dml`, matched by ID or an external ID field */
public inherited sharing class InvocableDmlUpsertRecords extends InvocableDml {
	// **** PUBLIC **** //
	/**
	 * @description Upserts every input's records in one DML operation, so a bulk run can't exhaust the DML limit
	 * One operation takes one set of settings, so the first input's apply to all
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	@InvocableMethod(
		category='Database Layer'
		configurationEditor='c-dml-records-editor'
		description='Insert or update one or more records, matched by ID or an external ID field, with control over the access level and partial success.'
		iconName='slds:standard:record'
		label='DML: Upsert Record(s)'
	)
	public static List<InvocableDml.Output> invoke(List<InvocableDml.Input> inputs) {
		return new InvocableDmlUpsertRecords()?.run(inputs);
	}

	/**
	 * @description Lists the fields the action's editor offers to match records on, like Flow Builder's own upsert
	 * Apex, unlike UI API, can tell which standard fields are ID lookups
	 * @param objectApiName The object to upsert, ex: "Account"
	 * @return The object's accessible external ID fields and standard ID lookup fields, except Id
	 * @throws System.AuraHandledException When the object doesn't exist
	 */
	@AuraEnabled(cacheable=true)
	public static List<InvocableDmlUpsertRecords.MatchField> getMatchFields(String objectApiName) {
		return new InvocableDmlUpsertRecords()?.initMatchFields(objectApiName);
	}

	/**
	 * @description Goes through DatabaseLayer.Dml, so plugins and MockDml apply to flows too
	 * @param records The records to upsert
	 * @param settings The input whose settings apply to the operation
	 * @return The results, in record order
	 */
	protected override List<InvocableDmlResult> doDml(List<SObject> records, InvocableDml.Input settings) {
		Boolean allOrNone = settings?.getAllOrNone();
		System.AccessLevel accessLevel = settings?.getAccessLevel();
		SObjectField externalIdField = this.getExternalIdField(records, settings);
		List<Database.UpsertResult> results = DatabaseLayer.Dml
			?.doUpsert(records, externalIdField, allOrNone, accessLevel);
		return InvocableDmlResult.fromList(results);
	}

	// **** PRIVATE **** //
	/** @description Only invoke and getMatchFields create instances, so callers go through them, like Flow does */
	private InvocableDmlUpsertRecords() {
	}

	/**
	 * @description Flow passes the field by name, and a blank name matches records on Id
	 * @param records Every input's records; the first one supplies the object
	 * @param settings The input whose external ID field applies to the operation
	 * @return The external ID field, or null to identify records by Id
	 * @throws System.IllegalArgumentException When the object has no field by that name
	 */
	private SObjectField getExternalIdField(List<SObject> records, InvocableDml.Input settings) {
		String fieldName = settings?.externalIdField?.trim();
		return String.isNotBlank(fieldName) ? this.findField(records, fieldName) : null;
	}

	/**
	 * @description Throws on an unknown name, since matching on Ids instead could duplicate records
	 * @param records Every input's records; the first one supplies the object
	 * @param fieldName The field's API name, in any case
	 * @return The object's field by that name
	 * @throws System.IllegalArgumentException When the object has no field by that name
	 */
	private SObjectField findField(List<SObject> records, String fieldName) {
		SObjectType objectType = records?.get(0)?.getSObjectType();
		DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(objectType);
		Map<String, SObjectField> fieldsByName = objectDescribe?.fields?.getMap();
		SObjectField field = fieldsByName?.get(fieldName);
		if (field != null) {
			return field;
		} else {
			String message = 'Invalid external ID field for ' + objectType + ': ' + fieldName;
			IllegalArgumentException error = new IllegalArgumentException(message);
			throw error;
		}
	}

	/**
	 * @description Lists the fields the editor offers to match records on
	 * @param objectApiName The object to upsert, ex: "Account"
	 * @return The object's accessible external ID fields and standard ID lookup fields, except Id
	 * @throws System.AuraHandledException When the object doesn't exist
	 */
	private List<InvocableDmlUpsertRecords.MatchField> initMatchFields(String objectApiName) {
		List<SObjectField> fields = DatabaseLayer.Utils.Schema.describeFields(objectApiName);
		List<InvocableDmlUpsertRecords.MatchField> matchFields = new List<InvocableDmlUpsertRecords.MatchField>{};
		for (SObjectField field : fields) {
			this.addMatchField(matchFields, field);
		}
		return matchFields;
	}

	/**
	 * @description Skips fields that upserts can't match on
	 * @param matchFields The fields the editor offers so far
	 * @param field The field to offer
	 */
	private void addMatchField(List<InvocableDmlUpsertRecords.MatchField> matchFields, SObjectField field) {
		DescribeFieldResult fieldDescribe = field?.getDescribe();
		if (this.isMatchable(fieldDescribe)) {
			InvocableDmlUpsertRecords.MatchField matchField = new InvocableDmlUpsertRecords.MatchField(fieldDescribe);
			matchFields?.add(matchField);
		}
	}

	/**
	 * @description Upserts can match on external ID fields and standard ID lookup fields
	 * Id is the default, so the editor offers it separately
	 * @param fieldDescribe The describe of the field to check
	 * @return Whether the running user can upsert on the field
	 */
	private Boolean isMatchable(DescribeFieldResult fieldDescribe) {
		Boolean isStandardLookup =
			fieldDescribe?.isIdLookup() == true &&
			fieldDescribe?.isCustom() == false &&
			fieldDescribe?.getName() != 'Id';
		return fieldDescribe?.isAccessible() == true && (fieldDescribe?.isExternalId() == true || isStandardLookup);
	}

	// **** INNER TYPES **** //
	/** @description A field the editor offers to match records on */
	public class MatchField {
		/** @description The editor lists fields by API name, like Flow Builder */
		@AuraEnabled
		public String apiName;
		/** @description Splits the editor's External ID and Standard Field lists */
		@AuraEnabled
		public Boolean isExternalId;
		/** @description Shown under the API name */
		@AuraEnabled
		public String label;

		/**
		 * @description Copies the describe details the editor needs
		 * @param fieldDescribe The field's describe
		 */
		private MatchField(DescribeFieldResult fieldDescribe) {
			this.apiName = fieldDescribe?.getName();
			this.isExternalId = fieldDescribe?.isExternalId();
			this.label = fieldDescribe?.getLabel();
		}
	}
}
