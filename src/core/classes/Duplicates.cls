/**
 * @description Runs Datacloud duplicate detection, and wraps its results in classes tests can build
 * Datacloud's own result classes have no public constructors, so tests can't fake them
 */
global inherited sharing virtual class Duplicates {
	// **** PUBLIC **** //
	/**
	 * @description Takes the factory, which only DatabaseLayer has, so callers go through DatabaseLayer.Duplicates
	 * @param factory The DatabaseLayer factory instance
	 */
	public Duplicates(DatabaseLayer factory) {
	}

	/**
	 * @description Executes duplicate detection on a list of SObject records
	 * @param records The records to check for duplicates
	 * @return List of FindDuplicatesResult wrapping Datacloud results
	 */
	global List<Duplicates.FindDuplicatesResult> findDuplicates(List<SObject> records) {
		return this.initRequest(records)?.process();
	}

	/**
	 * @description Executes duplicate detection on a list of record IDs
	 * @param recordIds The record IDs to check for duplicates
	 * @return List of FindDuplicatesResult wrapping Datacloud results
	 */
	global List<Duplicates.FindDuplicatesResult> findDuplicates(Iterable<Id> recordIds) {
		List<SObject> records = DatabaseLayer.Utils.SObjects.newSObjects(recordIds);
		return this.findDuplicates(records);
	}

	/**
	 * @description Executes duplicate detection on a single SObject record
	 * @param record The record to check for duplicates
	 * @return FindDuplicatesResult wrapping Datacloud result
	 */
	global Duplicates.FindDuplicatesResult findDuplicates(SObject record) {
		List<SObject> records = new List<SObject>{ record };
		return this.findDuplicates(records)?.get(0);
	}

	/**
	 * @description Executes duplicate detection on a single record ID
	 * @param recordId The record ID to check for duplicates
	 * @return FindDuplicatesResult wrapping Datacloud result
	 */
	global Duplicates.FindDuplicatesResult findDuplicates(Id recordId) {
		List<Id> recordIds = new List<Id>{ recordId };
		return this.findDuplicates(recordIds)?.get(0);
	}

	/**
	 * @description Virtual hook for MockDuplicates to override request creation
	 * @param records The list of SObject records to check for duplicates
	 * @return A configured Request instance
	 */
	protected virtual Duplicates.Request initRequest(List<SObject> records) {
		return new Duplicates.Request(records);
	}

	/** @description Wraps Datacloud.AdditionalInformationMap, a name-value pair of supplemental match data */
	global virtual class AdditionalInformationMap {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.AdditionalInformationMap nativeResult;
		/** @description The name of the additional information field */
		global String name {
			get {
				this.name = this.name ?? this.nativeResult?.name;
				return this.name;
			}
			protected set;
		}
		/** @description The value of the additional information field */
		global String value {
			get {
				this.value = this.value ?? this.nativeResult?.value;
				return this.value;
			}
			protected set;
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud additional information map
		 */
		protected AdditionalInformationMap(Datacloud.AdditionalInformationMap nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.AdditionalInformationMap.getName()
		 * @return The field name
		 */
		global String getName() {
			return this.name;
		}

		/**
		 * @description Mirrors Datacloud.AdditionalInformationMap.getValue()
		 * @return The field value
		 */
		global String getValue() {
			return this.value;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.AdditionalInformationMap instance
		 */
		global Datacloud.AdditionalInformationMap toDatacloudType() {
			return this.nativeResult;
		}
	}

	/** @description Wraps Datacloud.DuplicateResult, one duplicate rule's result for a record */
	global virtual class DuplicateResult {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.DuplicateResult nativeResult;
		/** @description Indicates whether saving the record is allowed despite duplicates */
		global Boolean allowSave {
			get {
				this.allowSave = this.allowSave ?? this.nativeResult?.allowSave;
				return this.allowSave;
			}
			protected set;
		}
		/** @description The name of the duplicate rule that was evaluated */
		global String duplicateRule {
			get {
				this.duplicateRule = this.duplicateRule ?? this.nativeResult?.duplicateRule;
				return this.duplicateRule;
			}
			protected set;
		}
		/** @description The entity type of the duplicate rule */
		global String duplicateRuleEntityType {
			get {
				this.duplicateRuleEntityType = this.duplicateRuleEntityType ??
					this.nativeResult?.duplicateRuleEntityType;
				return this.duplicateRuleEntityType;
			}
			protected set;
		}
		/** @description Any error message from the duplicate detection operation */
		global String errorMessage {
			get {
				this.errorMessage = this.errorMessage ?? this.nativeResult?.errorMessage;
				return this.errorMessage;
			}
			protected set;
		}
		/** @description List of match results containing matching records and their details */
		global List<Duplicates.MatchResult> matchResults {
			get {
				this.matchResults = this.matchResults ?? this.wrapMatchResults();
				return this.matchResults;
			}
			protected set;
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud duplicate result
		 */
		protected DuplicateResult(Datacloud.DuplicateResult nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.DuplicateResult.getDuplicateRule()
		 * @return Duplicate rule name
		 */
		global String getDuplicateRule() {
			return this.duplicateRule;
		}

		/**
		 * @description Mirrors Datacloud.DuplicateResult.getDuplicateRuleEntityType()
		 * @return Duplicate rule entity type
		 */
		global String getDuplicateRuleEntityType() {
			return this.duplicateRuleEntityType;
		}

		/**
		 * @description Mirrors Datacloud.DuplicateResult.getErrorMessage()
		 * @return Error message string
		 */
		global String getErrorMessage() {
			return this.errorMessage;
		}

		/**
		 * @description Mirrors Datacloud.DuplicateResult.getMatchResults()
		 * @return List of MatchResult wrappers
		 */
		global List<Duplicates.MatchResult> getMatchResults() {
			return this.matchResults;
		}

		/**
		 * @description Mirrors Datacloud.DuplicateResult.isAllowSave()
		 * @return Boolean indicating if save is allowed
		 */
		global Boolean isAllowSave() {
			return this.allowSave;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.DuplicateResult instance
		 */
		global Datacloud.DuplicateResult toDatacloudType() {
			return this.nativeResult;
		}

		/**
		 * @description Retrieves native match results from the wrapped Datacloud result
		 * @return List of native Datacloud match results or empty list if null
		 */
		private List<Datacloud.MatchResult> getNativeMatchResults() {
			return this.nativeResult?.matchResults ?? new List<Datacloud.MatchResult>{};
		}

		/**
		 * @description Wraps native match result objects
		 * @return List of wrapped MatchResult objects
		 */
		private List<Duplicates.MatchResult> wrapMatchResults() {
			List<Duplicates.MatchResult> wrappers = new List<Duplicates.MatchResult>{};
			for (Datacloud.MatchResult nativeMatchResult : this.getNativeMatchResults()) {
				Duplicates.MatchResult wrapper = new Duplicates.MatchResult(nativeMatchResult);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Wraps Datacloud.FieldDiff, how one field differs between a record and its match */
	global virtual class FieldDiff {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.FieldDiff nativeResult;
		/** @description The comparison value showing the difference for this field */
		global Object difference {
			get {
				this.difference = this.difference ?? this.nativeResult?.difference;
				return this.difference;
			}
			protected set;
		}
		/** @description The name of the field that differs */
		global String name {
			get {
				this.name = this.name ?? this.nativeResult?.name;
				return this.name;
			}
			protected set;
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud field diff
		 */
		protected FieldDiff(Datacloud.FieldDiff nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.FieldDiff.getDifference()
		 * @return Field value object
		 */
		global Object getDifference() {
			return this.difference;
		}

		/**
		 * @description Mirrors Datacloud.FieldDiff.getName()
		 * @return Field name string
		 */
		global String getName() {
			return this.name;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.FieldDiff instance
		 */
		global Datacloud.FieldDiff toDatacloudType() {
			return this.nativeResult;
		}
	}

	/** @description Wraps Datacloud.FindDuplicatesResult, the duplicate detection result for one record */
	global virtual class FindDuplicatesResult {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.FindDuplicatesResult nativeResult;
		/** @description List of duplicate results for each record that was checked */
		global List<Duplicates.DuplicateResult> duplicateResults {
			get {
				this.duplicateResults = this.duplicateResults ?? this.wrapDuplicateResults();
				return this.duplicateResults;
			}
			protected set;
		}
		/** @description List of errors that occurred during the duplicate detection operation */
		global List<Database.Error> errors {
			get {
				this.errors = this.errors ?? this.nativeResult?.errors;
				return this.errors;
			}
			protected set;
		}
		/** @description Indicates whether the duplicate detection operation was successful */
		global Boolean success {
			get {
				return this.nativeResult?.success ?? this.errors?.isEmpty() != false;
			}
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud find duplicates result
		 */
		protected FindDuplicatesResult(Datacloud.FindDuplicatesResult nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.FindDuplicatesResult.getDuplicateResults()
		 * @return List of DuplicateResult wrappers
		 */
		global List<Duplicates.DuplicateResult> getDuplicateResults() {
			return this.duplicateResults;
		}

		/**
		 * @description Mirrors Datacloud.FindDuplicatesResult.getErrors()
		 * @return List of Error wrappers
		 */
		global List<Database.Error> getErrors() {
			return this.errors;
		}

		/**
		 * @description Mirrors Datacloud.FindDuplicatesResult.isSuccess()
		 * @return Boolean indicating success
		 */
		global Boolean isSuccess() {
			return this.success;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.FindDuplicatesResult instance
		 */
		global Datacloud.FindDuplicatesResult toDatacloudType() {
			return this.nativeResult;
		}

		/**
		 * @description Retrieves native duplicate results from the wrapped Datacloud result
		 * @return List of native Datacloud duplicate results or empty list if null
		 */
		private List<Datacloud.DuplicateResult> getNativeDuplicateResults() {
			return this.nativeResult?.getDuplicateResults() ?? new List<Datacloud.DuplicateResult>{};
		}

		/**
		 * @description Wraps native duplicate result objects
		 * @return List of wrapped DuplicateResult objects
		 */
		private List<Duplicates.DuplicateResult> wrapDuplicateResults() {
			List<Duplicates.DuplicateResult> wrappers = new List<Duplicates.DuplicateResult>{};
			for (Datacloud.DuplicateResult nativeDuplicateResult : this.getNativeDuplicateResults()) {
				Duplicates.DuplicateResult wrapper = new Duplicates.DuplicateResult(nativeDuplicateResult);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Wraps Datacloud.MatchRecord, one matching record and its field differences */
	global virtual class MatchRecord {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.MatchRecord nativeResult;
		/** @description Additional information about the match as name-value pairs */
		global List<Duplicates.AdditionalInformationMap> additionalInformation {
			get {
				this.additionalInformation = this.additionalInformation ?? this.wrapAdditionalInformation();
				return this.additionalInformation;
			}
			protected set;
		}
		/** @description List of field differences between the original and matching record */
		global List<Duplicates.FieldDiff> fieldDiffs {
			get {
				this.fieldDiffs = this.fieldDiffs ?? this.wrapFieldDiffs();
				return this.fieldDiffs;
			}
			protected set;
		}
		/** @description The confidence score for this match */
		global Decimal matchConfidence {
			get {
				this.matchConfidence = this.matchConfidence ?? this.nativeResult?.matchConfidence;
				return this.matchConfidence;
			}
			protected set;
		}
		/** @description The matching SObject record */
		global SObject record {
			get {
				this.record = this.record ?? this.nativeResult?.record;
				return this.record;
			}
			protected set;
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud match record
		 */
		protected MatchRecord(Datacloud.MatchRecord nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.MatchRecord.getAdditionalInformation()
		 * @return List of additional information objects
		 */
		global List<Duplicates.AdditionalInformationMap> getAdditionalInformation() {
			return this.additionalInformation;
		}

		/**
		 * @description Mirrors Datacloud.MatchRecord.getFieldDiffs()
		 * @return List of FieldDiff wrappers
		 */
		global List<Duplicates.FieldDiff> getFieldDiffs() {
			return this.fieldDiffs;
		}

		/**
		 * @description Mirrors Datacloud.MatchRecord.getMatchConfidence()
		 * @return Match confidence as Decimal
		 */
		global Decimal getMatchConfidence() {
			return this.matchConfidence;
		}

		/**
		 * @description Mirrors Datacloud.MatchRecord.getRecord()
		 * @return The SObject record
		 */
		global SObject getRecord() {
			return this.record;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.MatchRecord instance
		 */
		global Datacloud.MatchRecord toDatacloudType() {
			return this.nativeResult;
		}

		/**
		 * @description Retrieves native additional information from the wrapped Datacloud result
		 * @return List of native Datacloud additional information maps or empty list if null
		 */
		private List<Datacloud.AdditionalInformationMap> getNativeAdditionalInformation() {
			return this.nativeResult?.additionalInformation ?? new List<Datacloud.AdditionalInformationMap>{};
		}

		/**
		 * @description Retrieves native field diffs from the wrapped Datacloud result
		 * @return List of native Datacloud field diffs or empty list if null
		 */
		private List<Datacloud.FieldDiff> getNativeFieldDiffs() {
			return this.nativeResult?.fieldDiffs ?? new List<Datacloud.FieldDiff>{};
		}

		/**
		 * @description Wraps native additional information objects
		 * @return List of wrapped AdditionalInformationMap objects
		 */
		private List<Duplicates.AdditionalInformationMap> wrapAdditionalInformation() {
			List<Duplicates.AdditionalInformationMap> wrappers = new List<Duplicates.AdditionalInformationMap>{};
			for (Datacloud.AdditionalInformationMap nativeEntry : this.getNativeAdditionalInformation()) {
				Duplicates.AdditionalInformationMap wrapper = new Duplicates.AdditionalInformationMap(nativeEntry);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}

		/**
		 * @description Wraps native field difference objects
		 * @return List of wrapped FieldDiff objects
		 */
		private List<Duplicates.FieldDiff> wrapFieldDiffs() {
			List<Duplicates.FieldDiff> wrappers = new List<Duplicates.FieldDiff>{};
			for (Datacloud.FieldDiff nativeFieldDiff : this.getNativeFieldDiffs()) {
				Duplicates.FieldDiff wrapper = new Duplicates.FieldDiff(nativeFieldDiff);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Wraps Datacloud.MatchResult, one matching rule's matches */
	global virtual class MatchResult {
		/** @description The wrapped Datacloud result, or null for a mock */
		private transient Datacloud.MatchResult nativeResult;
		/** @description The entity type for this match result */
		global String entityType {
			get {
				this.entityType = this.entityType ?? this.nativeResult?.entityType;
				return this.entityType;
			}
			protected set;
		}
		/** @description List of errors that occurred during matching */
		global List<Database.Error> errors {
			get {
				this.errors = this.errors ?? this.nativeResult?.errors;
				return this.errors;
			}
			protected set;
		}
		/** @description The name of the match engine used for this result */
		global String matchEngine {
			get {
				this.matchEngine = this.matchEngine ?? this.nativeResult?.matchEngine;
				return this.matchEngine;
			}
			protected set;
		}
		/** @description List of matching records found by this rule */
		global List<Duplicates.MatchRecord> matchRecords {
			get {
				this.matchRecords = this.matchRecords ?? this.wrapMatchRecords();
				return this.matchRecords;
			}
			protected set;
		}
		/** @description The name of the duplicate rule that generated this match result */
		global String rule {
			get {
				this.rule = this.rule ?? this.nativeResult?.rule;
				return this.rule;
			}
			protected set;
		}
		/** @description The number of matching records found */
		global Integer size {
			get {
				return this.nativeResult?.getSize() ?? this.matchRecords?.size() ?? 0;
			}
		}
		/** @description Indicates whether the match operation was successful */
		global Boolean success {
			get {
				return this.nativeResult?.success ?? this.errors?.isEmpty() != false;
			}
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * @param nativeResult The native Datacloud match result
		 */
		protected MatchResult(Datacloud.MatchResult nativeResult) {
			this.nativeResult = nativeResult;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getEntityType()
		 * @return Entity type string
		 */
		global String getEntityType() {
			return this.entityType;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getErrors()
		 * @return List of Error wrappers
		 */
		global List<Database.Error> getErrors() {
			return this.errors;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getMatchEngine()
		 * @return Match engine name
		 */
		global String getMatchEngine() {
			return this.matchEngine;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getMatchRecords()
		 * @return List of MatchRecord wrappers
		 */
		global List<Duplicates.MatchRecord> getMatchRecords() {
			return this.matchRecords;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getRule()
		 * @return Rule name string
		 */
		global String getRule() {
			return this.rule;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.getSize()
		 * @return Match count
		 */
		global Integer getSize() {
			return this.size;
		}

		/**
		 * @description Mirrors Datacloud.MatchResult.isSuccess()
		 * @return Boolean indicating success
		 */
		global Boolean isSuccess() {
			return this.success;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Datacloud type; null for a mock
		 * @return The wrapped Datacloud.MatchResult instance
		 */
		global Datacloud.MatchResult toDatacloudType() {
			return this.nativeResult;
		}

		/**
		 * @description Retrieves native match records from the wrapped Datacloud result
		 * @return List of native Datacloud match records or empty list if null
		 */
		private List<Datacloud.MatchRecord> getNativeMatchRecords() {
			return this.nativeResult?.matchRecords ?? new List<Datacloud.MatchRecord>{};
		}

		/**
		 * @description Wraps native match record objects
		 * @return List of wrapped MatchRecord objects
		 */
		private List<Duplicates.MatchRecord> wrapMatchRecords() {
			List<Duplicates.MatchRecord> wrappers = new List<Duplicates.MatchRecord>{};
			for (Datacloud.MatchRecord nativeMatchRecord : this.getNativeMatchRecords()) {
				Duplicates.MatchRecord wrapper = new Duplicates.MatchRecord(nativeMatchRecord);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Runs one findDuplicates call against Datacloud; MockDuplicates overrides it to simulate results */
	public inherited sharing virtual class Request {
		/** @description The records to check for duplicates */
		protected List<SObject> records { get; private set; }

		/**
		 * @description Holds the records until process runs
		 * @param records The list of SObject records to check for duplicates
		 */
		protected Request(List<SObject> records) {
			this.records = records;
		}

		/**
		 * @description Executes the duplicate detection request against native Datacloud APIs
		 * @return List of FindDuplicatesResult wrapping native Datacloud results
		 */
		protected virtual List<Duplicates.FindDuplicatesResult> process() {
			List<Datacloud.FindDuplicatesResult> nativeResults = Datacloud.FindDuplicates.findDuplicates(this.records);
			List<Duplicates.FindDuplicatesResult> wrappedResults = this.wrap(nativeResults);
			return wrappedResults;
		}

		/**
		 * @description Wraps native results in mockable wrapper classes
		 * @param nativeResults The native result list (if available)
		 * @return List of wrapped FindDuplicatesResult objects
		 */
		private List<Duplicates.FindDuplicatesResult> wrap(List<Datacloud.FindDuplicatesResult> nativeResults) {
			List<Duplicates.FindDuplicatesResult> wrappedResults = new List<Duplicates.FindDuplicatesResult>{};
			for (Datacloud.FindDuplicatesResult nativeResult : nativeResults) {
				Duplicates.FindDuplicatesResult wrappedResult = new Duplicates.FindDuplicatesResult(nativeResult);
				wrappedResults?.add(wrappedResult);
			}
			return wrappedResults;
		}
	}
}
