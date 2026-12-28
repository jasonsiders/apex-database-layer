/**
 * @description Shared by the DML flow actions: their inputs, outputs, and bulk handling
 * Each action supplies its DML operation, via `doDml`
 */
public abstract inherited sharing class InvocableDml {
	// **** CONSTANTS **** //
	/** @description Opts the org into SYSTEM_MODE; off by default, see `Input.getAccessLevel` */
	private static final String SYSTEM_MODE_PARAMETER = 'InvocableDmlSystemMode';
	/** @description Opts the org into SYSTEM_MODE without sharing; off by default, see `Input.isWithoutSharing` */
	private static final String WITHOUT_SHARING_PARAMETER = 'InvocableDmlSystemModeWithoutSharing';

	// **** PUBLIC **** //
	/**
	 * @description Interviews share one DML operation, so a bulk run can't exhaust the DML statement limit
	 * One operation takes one set of settings, so the first input's apply to all
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	public List<InvocableDml.Output> run(List<InvocableDml.Input> inputs) {
		List<InvocableDml.Output> outputs = this.initOutputs(inputs);
		List<SObject> records = this.collectRecords(outputs);
		if (records?.isEmpty() == false) {
			InvocableDml.Input settings = inputs?.get(0);
			List<InvocableDmlResult> results = this.runMergedDml(records, settings);
			this.distributeResults(outputs, results);
		}
		return outputs;
	}

	/**
	 * @description The DML operation the action performs, ex: insert
	 * @param records Every input's records, with records that share an Id merged into one
	 * @param settings The input whose settings apply to the operation
	 * @return The results, in record order
	 */
	protected abstract List<InvocableDmlResult> doDml(List<SObject> records, InvocableDml.Input settings);

	// **** PRIVATE **** //
	/**
	 * @description Lists every input's records in one list, so they share one DML operation
	 * @param outputs One output per input
	 * @return Every record, in output order
	 */
	private List<SObject> collectRecords(List<InvocableDml.Output> outputs) {
		List<SObject> records = new List<SObject>{};
		for (InvocableDml.Output output : outputs) {
			records?.addAll(output?.recordCollection);
		}
		return records;
	}

	/**
	 * @description Results come back in record order, so each output takes the next ones, one per record
	 * @param outputs One output per input
	 * @param results The results of the DML operation, in record order
	 */
	private void distributeResults(List<InvocableDml.Output> outputs, List<InvocableDmlResult> results) {
		Iterator<InvocableDmlResult> remaining = results?.iterator();
		for (InvocableDml.Output output : outputs) {
			output?.addResults(remaining);
		}
	}

	/**
	 * @description Each output holds its input's records, so results can be matched back to it
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	private List<InvocableDml.Output> initOutputs(List<InvocableDml.Input> inputs) {
		List<InvocableDml.Output> outputs = new List<InvocableDml.Output>{};
		for (InvocableDml.Input input : inputs) {
			InvocableDml.Output output = input?.toOutput();
			outputs?.add(output);
		}
		return outputs;
	}

	/**
	 * @description Runs the operation on the merged records, in SYSTEM_MODE without sharing when the settings opt in
	 * @param records Every input's records, in output order
	 * @param settings The input whose settings apply to the operation
	 * @return One result per input record, in input order
	 */
	private List<InvocableDmlResult> runMergedDml(List<SObject> records, InvocableDml.Input settings) {
		InvocableDml.MergedRecords merged = new InvocableDml.MergedRecords(records);
		List<InvocableDmlResult> mergedResults = settings?.isWithoutSharing() == true
			? new InvocableDml.SystemModeRunner().run(this, merged.records, settings)
			: this.doDml(merged.records, settings);
		return merged?.expandResults(mergedResults);
	}

	// **** INNER TYPES **** //
	/** @description Flat, primitive inputs, since Flow can't round-trip nested Apex-defined types in an editor */
	public class Input {
		/** @description Text, not an enum, since Flow can't pass System.AccessLevel */
		@InvocableVariable(
			label='Access Level'
			description='USER_MODE (default) enforces the running user\'s object permissions, field-level security, and sharing rules. SYSTEM_MODE, allowed only when the InvocableDmlSystemMode Database Layer Parameter is true, ignores object permissions and field-level security, but sharing rules still apply unless the InvocableDmlSystemModeWithoutSharing Database Layer Parameter is true.'
		)
		public String accessLevel;
		/** @description Defaults to true, matching DML statements, so failures aren't silently ignored */
		@InvocableVariable(
			label='All or None'
			description='When true (default), any failure rolls back every record and fails the action. When false, valid records are processed, and failures are reported in the results.'
		)
		public Boolean allOrNone;
		/** @description Maps to Database.DmlOptions.DuplicateRuleHeader.AllowSave */
		@InvocableVariable(
			label='Allow Duplicates'
			description='Save records that a duplicate rule would otherwise alert on.'
		)
		public Boolean allowDuplicates;
		/** @description Maps to Database.DmlOptions.AllowFieldTruncation */
		@InvocableVariable(
			label='Allow Field Truncation'
			description='Truncate text values that are too long for their field, instead of failing.'
		)
		public Boolean allowFieldTruncation;
		/** @description Maps to Database.DmlOptions.AssignmentRuleHeader.AssignmentRuleId */
		@InvocableVariable(
			label='Assignment Rule ID'
			description='The ID of a specific Lead or Case assignment rule to run. Rule IDs differ between orgs, so use a resource, ex: an ID from Get Records on Assignment Rule, instead of typing one in.'
		)
		public Id assignmentRuleId;
		/** @description Text, not an SObjectField, since Flow can't pass one; upserts only */
		@InvocableVariable(
			label='External ID Field'
			description='The API name of the external ID field that matches records to upsert, ex: "External_Id__c". When blank, records match on their ID.'
		)
		public String externalIdField;
		/** @description Maps to Database.DmlOptions.LocaleOptions */
		@InvocableVariable(
			label='Locale Options'
			description='The language of any labels returned by the operation, ex: "en_US".'
		)
		public String localeOptions;
		/** @description Separate from the collection, since Flow can't pass a single record to a collection input */
		@InvocableVariable(label='Record' description='A single record.')
		public SObject record;
		/** @description The action's editor sets this or the single record, never both */
		@InvocableVariable(label='Record Collection' description='A collection of records.')
		public List<SObject> recordCollection;
		/** @description Maps to Database.DmlOptions.DuplicateRuleHeader.RunAsCurrentUser */
		@InvocableVariable(
			label='Run Duplicate Rules as Current User'
			description='Enforce the running user\'s sharing rules when duplicate rules look for duplicates.'
		)
		public Boolean runDuplicateRulesAsCurrentUser;
		/** @description Maps to Database.DmlOptions.EmailHeader.TriggerAutoResponseEmail */
		@InvocableVariable(
			label='Trigger Auto-Response Email'
			description='Send auto-response emails for new Leads and Cases.'
		)
		public Boolean triggerAutoResponseEmail;
		/** @description Maps to Database.DmlOptions.EmailHeader.TriggerOtherEmail */
		@InvocableVariable(label='Trigger Other Email' description='Send email to recipients outside the org.')
		public Boolean triggerOtherEmail;
		/** @description Maps to Database.DmlOptions.EmailHeader.TriggerUserEmail */
		@InvocableVariable(
			label='Trigger User Email'
			description='Send email to users in the org, ex: when a Case or Task is assigned.'
		)
		public Boolean triggerUserEmail;
		/** @description Maps to Database.DmlOptions.AssignmentRuleHeader.UseDefaultRule */
		@InvocableVariable(
			label='Use Default Assignment Rule'
			description='Run the default active assignment rule for Leads and Cases.'
		)
		public Boolean useDefaultAssignmentRule;

		/**
		 * @description Defaults to true, matching DML statements
		 * @return Whether any failure should roll back every record
		 */
		public Boolean getAllOrNone() {
			return this.allOrNone ?? true;
		}

		/**
		 * @description Parsed by `DatabaseLayerUtils.AccessLevels.parseOptedIn`
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value is unknown, or is SYSTEM_MODE without the opt-in
		 */
		public System.AccessLevel getAccessLevel() {
			return DatabaseLayer.Utils.AccessLevels.parseOptedIn(this.accessLevel, InvocableDml.SYSTEM_MODE_PARAMETER);
		}

		/**
		 * @description SYSTEM_MODE ignores sharing only on opt-in, since REST API callers can choose the records
		 * Otherwise `Dml` inherits sharing from its caller, and Flow calls the action with none
		 * @return True for SYSTEM_MODE, when the `InvocableDmlSystemModeWithoutSharing` parameter is "true"
		 */
		public Boolean isWithoutSharing() {
			// The parameter first, so orgs that don't opt in never parse an access level that Empty Recycle Bin ignores
			Boolean isOptedIn = DatabaseLayer.Utils?.isParameterEnabled(InvocableDml.WITHOUT_SHARING_PARAMETER) == true;
			return isOptedIn && this.getAccessLevel() == System.AccessLevel.SYSTEM_MODE;
		}

		/**
		 * @description Unset booleans default to false, matching a new Database.DmlOptions, except OptAllOrNone
		 * @return The DML options
		 */
		public Database.DmlOptions initDmlOptions() {
			Database.DmlOptions options = new Database.DmlOptions();
			options.AllowFieldTruncation = this.allowFieldTruncation ?? false;
			options.AssignmentRuleHeader.AssignmentRuleId = this.assignmentRuleId;
			options.AssignmentRuleHeader.UseDefaultRule = this.useDefaultAssignmentRule ?? false;
			options.DuplicateRuleHeader.AllowSave = this.allowDuplicates ?? false;
			options.DuplicateRuleHeader.RunAsCurrentUser = this.runDuplicateRulesAsCurrentUser ?? false;
			options.EmailHeader.TriggerAutoResponseEmail = this.triggerAutoResponseEmail ?? false;
			options.EmailHeader.TriggerOtherEmail = this.triggerOtherEmail ?? false;
			options.EmailHeader.TriggerUserEmail = this.triggerUserEmail ?? false;
			options.LocaleOptions = this.localeOptions;
			options.OptAllOrNone = this.getAllOrNone();
			return options;
		}

		/**
		 * @description Treats the single record and the collection alike, so the rest of the action handles one list
		 * @return An output holding this input's records until they're processed
		 */
		private InvocableDml.Output toOutput() {
			List<SObject> records = this.record == null ? new List<SObject>{} : new List<SObject>{ this.record };
			records?.addAll(this.recordCollection ?? new List<SObject>{});
			return new InvocableDml.Output(records);
		}
	}

	/** @description Single and collection variants of each output, so flows of either shape can use them directly */
	public class Output {
		/** @description Lets single-record flows use the record without a collection */
		@InvocableVariable(label='Record' description='The processed record. For a collection, the first record.')
		public SObject record;
		/** @description Processed records, in input order, since Flow can't see Ids set on its inputs */
		@InvocableVariable(
			label='Record Collection'
			description='The processed records, in input order. Inserted and upserted records include their new IDs.'
		)
		public List<SObject> recordCollection;
		/** @description Lets single-record flows check the outcome without a collection */
		@InvocableVariable(label='Result' description='The result for the record. For a collection, the first result.')
		public InvocableDmlResult result;
		/** @description One result per record, in input order, for partial-success handling */
		@InvocableVariable(label='Result Collection' description='One result per record, in input order.')
		public List<InvocableDmlResult> resultCollection;

		/** @description Invocable variable classes need an accessible no-arg constructor */
		public Output() {
			this.recordCollection = new List<SObject>{};
			this.resultCollection = new List<InvocableDmlResult>{};
		}

		/**
		 * @description Holds the input's records until they're processed; DML sets their Ids in place
		 * @param records The input's records
		 */
		private Output(List<SObject> records) {
			this.recordCollection = records;
			this.resultCollection = new List<InvocableDmlResult>{};
			this.record = this.findFirstRecord();
		}

		/**
		 * @description Takes the next result for each of its records; DML already set their Ids in place
		 * @param remaining The results not yet taken, in record order
		 */
		private void addResults(Iterator<InvocableDmlResult> remaining) {
			for (Integer index = 0; index < this.recordCollection?.size(); index++) {
				InvocableDmlResult result = remaining?.next();
				this.resultCollection?.add(result);
			}
			this.result = this.resultCollection?.isEmpty() == false ? this.resultCollection?.get(0) : null;
		}

		/**
		 * @description Checks for records first, since `get(0)` throws on an empty list, even with `?.`
		 * @return The first record, or null for an input without records
		 */
		private SObject findFirstRecord() {
			return this.recordCollection?.isEmpty() == false ? this.recordCollection?.get(0) : null;
		}
	}

	/** @description Merges records that share an Id, since one DML operation rejects an Id listed twice */
	private class MergedRecords {
		/** @description For each input record, in order, the index of the record it was listed or merged as */
		private List<Integer> positions;
		/** @description Finds the record a later one with the same Id merges into */
		private Map<Id, Integer> positionsById;
		/** @description The records for the DML operation; records without an Id keep their order and instance */
		private List<SObject> records;

		/**
		 * @description Lists each record once per Id; records without an Id, ex: inserts, are listed as they are
		 * @param originals Every input's records, in output order
		 */
		private MergedRecords(List<SObject> originals) {
			this.positions = new List<Integer>{};
			this.positionsById = new Map<Id, Integer>{};
			this.records = new List<SObject>{};
			this.addRecords(originals);
		}

		/**
		 * @description Gives each input record the result of the record it was listed or merged as
		 * @param results The DML operation's results, in merged record order
		 * @return One result per input record, in input order
		 */
		private List<InvocableDmlResult> expandResults(List<InvocableDmlResult> results) {
			List<InvocableDmlResult> expanded = new List<InvocableDmlResult>{};
			for (Integer position : this.positions) {
				InvocableDmlResult result = results?.get(position);
				expanded?.add(result);
			}
			return expanded;
		}

		/**
		 * @description In input order, so a later record's populated fields win over an earlier one's
		 * @param originals Every input's records, in output order
		 */
		private void addRecords(List<SObject> originals) {
			for (SObject original : originals) {
				this.addRecord(original);
			}
		}

		/**
		 * @description Lists a record, or merges it into an earlier record with the same Id
		 * @param original An input's record
		 */
		private void addRecord(SObject original) {
			Integer listedPosition = this.positionsById?.get(original?.Id);
			Integer position = listedPosition == null
				? this.appendRecord(original)
				: this.mergeRecord(listedPosition, original);
			this.positions?.add(position);
		}

		/**
		 * @description Lists a record no earlier record shares an Id with
		 * @param original An input's record
		 * @return The record's index
		 */
		private Integer appendRecord(SObject original) {
			Integer position = this.records?.size();
			this.records?.add(original);
			if (original?.Id != null) {
				this.positionsById?.put(original?.Id, position);
			}
			return position;
		}

		/**
		 * @description Replaces the listed record with a copy that has the later record's populated fields too
		 * @param position The listed record's index
		 * @param later An input's record with the same Id
		 * @return The listed record's index
		 */
		private Integer mergeRecord(Integer position, SObject later) {
			SObject earlier = this.records?.get(position);
			SObject merged = this.mergeFields(earlier, later);
			this.records?.set(position, merged);
			return position;
		}

		/**
		 * @description Through JSON, since SObject.put rejects read-only, compound, and relationship fields
		 * Neither input record changes
		 * @param earlier The listed record
		 * @param later A record with the same Id, whose populated fields win
		 * @return A new record with both records' populated fields
		 */
		private SObject mergeFields(SObject earlier, SObject later) {
			Map<String, Object> fields = this.toFieldMap(earlier);
			Map<String, Object> laterFields = this.toFieldMap(later);
			fields?.putAll(laterFields);
			String serialized = JSON.serialize(fields, false);
			return (SObject) JSON.deserialize(serialized, SObject.class);
		}

		/**
		 * @description Keeps fields set to null, so a later record can still clear a field
		 * @param record The record to convert
		 * @return The record's populated fields, by name, plus its type in `attributes`
		 */
		private Map<String, Object> toFieldMap(SObject record) {
			String serialized = JSON.serialize(record, false);
			return (Map<String, Object>) JSON.deserializeUntyped(serialized);
		}
	}

	/** @description Runs DML without sharing, which `Dml` inherits, since it's `inherited sharing` */
	private without sharing class SystemModeRunner {
		/**
		 * @description Runs the action's DML operation
		 * @param action The DML action
		 * @param records Every input's records, with records that share an Id merged into one
		 * @param settings A SYSTEM_MODE input, whose settings apply to the operation
		 * @return The results, in record order
		 */
		private List<InvocableDmlResult> run(InvocableDml action, List<SObject> records, InvocableDml.Input settings) {
			return action?.doDml(records, settings);
		}
	}
}
