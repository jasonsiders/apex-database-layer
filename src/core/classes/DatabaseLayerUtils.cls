/**
 * @description Internal utility class providing framework-specific functionality in a pseudo-namespace pattern.
 */
// Inner utilities count toward the class total; no single method scores above 3
@SuppressWarnings('PMD.CognitiveComplexity')
public without sharing class DatabaseLayerUtils {
	// Matches the SOQL date literal grammar: the fixed keywords, plus the parameterized <LITERAL>:<n> forms.
	// See https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_dateformats.htm
	private static final Pattern DATE_LITERAL_PATTERN = Pattern.compile(
		'(?i)^(YESTERDAY|TODAY|TOMORROW|(LAST|THIS|NEXT)_(WEEK|MONTH|QUARTER|YEAR|FISCAL_QUARTER|FISCAL_YEAR)|' +
			'(LAST|NEXT)_90_DAYS|(LAST_N|NEXT_N)_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS):\\d+|' +
			'N_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS)_AGO:\\d+)$'
	);
	// Note: These properties do not use traditional naming conventions to support a 'namespace-like' API
	/**
	 * @description Utility for converting System.AccessLevel to and from its name.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.AccessLevels AccessLevels { get; private set; }
	/**
	 * @description Utility for managing Schema.ChildRelationship objects.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.ChildRelationships ChildRelationships { get; private set; }
	/**
	 * @description Checks the transaction's governor limits before an operation spends them. Tests replace it to fake
	 * a spent budget.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	@TestVisible
	public DatabaseLayerUtils.Limits Limits { get; private set; }
	/**
	 * @description Utility for describing objects and fields the way SOQL reads them.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public final DatabaseLayerUtils.Schema Schema { get; private set; }

	/**
	 * @description Utility for working with SObject instances.
	 */
	@SuppressWarnings('PMD.PropertyNamingConventions')
	public DatabaseLayerUtils.SObjects SObjects { get; private set; }

	private Map<String, String> parameters {
		get {
			this.parameters = this.parameters ?? this.loadParameters();
			return this.parameters;
		}
		private set;
	}

	/**
	 * @description Constructor that initializes all utility sub-components
	 * @param factory The DatabaseLayer factory instance
	 */
	@SuppressWarnings('PMD.EmptyStatementBlock')
	public DatabaseLayerUtils(DatabaseLayer factory) {
		this.AccessLevels = new DatabaseLayerUtils.AccessLevels();
		this.ChildRelationships = new DatabaseLayerUtils.ChildRelationships();
		this.Limits = new DatabaseLayerUtils.Limits();
		this.Schema = new DatabaseLayerUtils.Schema();
		this.SObjects = new DatabaseLayerUtils.SObjects();
	}

	/**
	 * @description Retrieves the value of a named DatabaseLayerParameter__mdt record.
	 * @param developerName The DeveloperName of the parameter to retrieve
	 * @return The Value__c of the matching parameter, or null if not found
	 */
	public String getParameter(String developerName) {
		return this.parameters?.get(developerName);
	}

	/**
	 * @description Parameters that opt an org in to a behavior are on only when set to "true"
	 * @param developerName The parameter's DeveloperName
	 * @return True when the parameter's value is "true"
	 */
	public Boolean isParameterEnabled(String developerName) {
		return this.getParameter(developerName) == 'true';
	}

	/**
	 * @description Date literals are rendered as-is, since SOQL can't bind them, so only SOQL's own literals pass
	 * @param value The text to check, ex: LAST_N_DAYS:7
	 * @return True when the value is a SOQL date literal
	 */
	public Boolean isDateLiteral(String value) {
		return value != null && DatabaseLayerUtils.DATE_LITERAL_PATTERN?.matcher(value)?.matches() == true;
	}

	private Map<String, String> loadParameters() {
		Map<String, String> result = new Map<String, String>();
		Map<String, SObject> allParameters = DatabaseLayer.Cmdt
			?.ofType(DatabaseLayerParameter__mdt.SObjectType)
			?.getAll();
		if (allParameters != null) {
			for (SObject record : allParameters.values()) {
				DatabaseLayerParameter__mdt param = (DatabaseLayerParameter__mdt) record;
				result.put(param.DeveloperName, param.Value__c);
			}
		}
		return result;
	}

	/**
	 * @description Clears the cached DatabaseLayerParameter__mdt values, so the next read reads them again
	 */
	public void resetParameters() {
		this.parameters = null;
	}

	// **** INNER **** //
	/**
	 * @description Utility for converting System.AccessLevel, which has no name() and doesn't serialize, to and from
	 * its name, ex: for flow inputs and JSON output
	 */
	public class AccessLevels {
		/** @description Flows pass access levels as text, so each valid value maps to its System.AccessLevel **/
		private final Map<String, System.AccessLevel> levelsByName;

		/**
		 * @description Private, so only this file constructs it
		 */
		private AccessLevels() {
			this.levelsByName = new Map<String, System.AccessLevel>{
				'SYSTEM_MODE' => System.AccessLevel.SYSTEM_MODE,
				'USER_MODE' => System.AccessLevel.USER_MODE
			};
		}

		/**
		 * @description Names an access level, the reverse of {@link parse}
		 * @param level The access level
		 * @return SYSTEM_MODE, or USER_MODE for anything else, including null
		 */
		public String getName(System.AccessLevel level) {
			return (level == System.AccessLevel.SYSTEM_MODE) ? 'SYSTEM_MODE' : 'USER_MODE';
		}

		/**
		 * @description Blank runs in the safer USER_MODE; anything else must name an access level exactly, so a typo fails
		 * instead of running in a mode the caller didn't ask for
		 * @param name The access level's name, ex: from a flow input
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value isn't blank, USER_MODE, or SYSTEM_MODE
		 */
		public System.AccessLevel parse(String name) {
			String levelName = String.isBlank(name) ? 'USER_MODE' : name;
			System.AccessLevel level = this.levelsByName?.get(levelName);
			if (level == null) {
				throw new IllegalArgumentException('Invalid access level: ' + levelName);
			}
			return level;
		}

		/**
		 * @description Like {@link parse}, but SYSTEM_MODE needs the org's opt-in, since it ignores object permissions and
		 * field-level security, and anyone with access to a flow action's class can call it through the REST API
		 * @param name The access level's name, ex: from a flow input
		 * @param parameterName The DatabaseLayerParameter__mdt that must be "true" to allow SYSTEM_MODE
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value isn't valid, or is SYSTEM_MODE without the opt-in
		 */
		public System.AccessLevel parseOptedIn(String name, String parameterName) {
			System.AccessLevel level = this.parse(name);
			Boolean isOptedIn = DatabaseLayer.Utils?.isParameterEnabled(parameterName) == true;
			if (level == System.AccessLevel.SYSTEM_MODE && isOptedIn == false) {
				throw new IllegalArgumentException(
					'SYSTEM_MODE is off in this org: set the ' + parameterName + ' Database Layer Parameter to "true"'
				);
			}
			return level;
		}
	}

	/**
	 * @description Utility for retrieving and caching Schema.ChildRelationship objects from SObjectFields.
	 * Provides efficient access to relationship metadata with built-in caching for performance.
	 */
	public class ChildRelationships {
		@TestVisible
		private Map<SObjectType, DatabaseLayerUtils.CachedDescribe> describes;

		/**
		 * @description Constructor for ChildRelationships class
		 */
		private ChildRelationships() {
			this.describes = new Map<SObjectType, DatabaseLayerUtils.CachedDescribe>();
		}

		/**
		 * @description Retrieves the child relationship for a lookup field on a specific parent object type.
		 * @param lookupField The lookup field to find the relationship for
		 * @param referenceTo The parent SObject type
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField, SObjectType referenceTo) {
			return this.getDescribeFromCache(referenceTo)?.get(lookupField);
		}

		/**
		 * @description Retrieves the child relationship for a non-polymorphic lookup field.
		 * @param lookupField The lookup field to find the relationship for
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField) {
			List<SObjectType> references = lookupField?.getDescribe()?.getReferenceTo();
			// Note: the Schema.getReferenceTo() method returns a List<SObjectType>, not a single SObjectType.
			// Typically, a field is only be related to a single SObjectType; excluding polymorphic fields (ie, Task.WhatId).
			SObjectType referenceTo = references?.isEmpty() == false ? references?.get(0) : null;
			return this.getChildRelationshipFrom(lookupField, referenceTo);
		}

		private DatabaseLayerUtils.CachedDescribe getDescribeFromCache(SObjectType objectType) {
			// Retrieves a CachedDescribe object, which represents a cached Schema.ChildRelationships for the SObjectType
			DatabaseLayerUtils.CachedDescribe describe = this.describes?.containsKey(objectType)
				? this.describes?.get(objectType)
				: new DatabaseLayerUtils.CachedDescribe(objectType);
			this.describes?.put(objectType, describe);
			return describe;
		}
	}

	/**
	 * @description Checks a governor limit before an operation spends it, and throws a catchable
	 * {@link DatabaseLayer.LimitException} where the platform would throw an uncatchable System.LimitException.
	 * Tests extend it to report a spent budget.
	 */
	public virtual class Limits {
		/**
		 * @description Checks that one more DML statement, and the given number of rows, fit the budget
		 * @param numRecords The number of rows the statement spends
		 * @throws DatabaseLayer.LimitException When the statement or its rows would exceed the limit
		 */
		public void checkDml(Integer numRecords) {
			this.checkDmlStatements();
			Integer rows = this.getDmlRows() + numRecords;
			Integer maxRows = System.Limits.getLimitDmlRows();
			this.checkLimit('DML rows', rows, maxRows);
		}

		/**
		 * @description Checks that one more DML statement fits the budget, ex: for a savepoint, which spends no rows
		 * @throws DatabaseLayer.LimitException When the statement would exceed the limit
		 */
		public void checkDmlStatements() {
			Integer statements = this.getDmlStatements() + 1;
			Integer maxStatements = System.Limits.getLimitDmlStatements();
			this.checkLimit('DML statements', statements, maxStatements);
		}

		/**
		 * @description Checks that one more cursor fetch, and the rows it fetches, fit the budget. Each fetch also spends
		 * a SOQL query.
		 * @param numRows The number of rows the fetch spends
		 * @throws DatabaseLayer.LimitException When the fetch, its query, or its rows would exceed the limit
		 */
		public void checkFetch(Integer numRows) {
			this.checkQueries(0);
			Integer fetchCalls = this.getFetchCallsOnApexCursor() + 1;
			Integer maxFetchCalls = System.Limits.getLimitFetchCallsOnApexCursor();
			this.checkLimit('fetch calls on Apex cursors', fetchCalls, maxFetchCalls);
			Integer rows = this.getQueryRows() + (numRows ?? 0);
			Integer maxRows = System.Limits.getLimitQueryRows();
			this.checkLimit('query rows', rows, maxRows);
		}

		/**
		 * @description Checks that one more SOQL query, and its relationship subqueries, fit the budget
		 * @param numSubqueries The number of relationship subqueries the query spends
		 * @throws DatabaseLayer.LimitException When the query or its subqueries would exceed the limit
		 */
		public void checkQueries(Integer numSubqueries) {
			Integer queries = this.getQueries() + 1;
			Integer maxQueries = System.Limits.getLimitQueries();
			this.checkLimit('SOQL queries', queries, maxQueries);
			Integer aggregateQueries = this.getAggregateQueries() + numSubqueries;
			Integer maxAggregateQueries = System.Limits.getLimitAggregateQueries();
			this.checkLimit('aggregate queries', aggregateQueries, maxAggregateQueries);
		}

		/**
		 * @description The relationship subqueries the transaction has spent
		 * @return System.Limits.getAggregateQueries()
		 */
		protected virtual Integer getAggregateQueries() {
			return System.Limits.getAggregateQueries();
		}

		/**
		 * @description The DML rows the transaction has spent
		 * @return System.Limits.getDmlRows()
		 */
		protected virtual Integer getDmlRows() {
			return System.Limits.getDmlRows();
		}

		/**
		 * @description The DML statements the transaction has spent
		 * @return System.Limits.getDmlStatements()
		 */
		protected virtual Integer getDmlStatements() {
			return System.Limits.getDmlStatements();
		}

		/**
		 * @description The cursor fetch calls the transaction has spent
		 * @return System.Limits.getFetchCallsOnApexCursor()
		 */
		protected virtual Integer getFetchCallsOnApexCursor() {
			return System.Limits.getFetchCallsOnApexCursor();
		}

		/**
		 * @description The SOQL queries the transaction has spent
		 * @return System.Limits.getQueries()
		 */
		protected virtual Integer getQueries() {
			return System.Limits.getQueries();
		}

		/**
		 * @description The SOQL query rows the transaction has spent
		 * @return System.Limits.getQueryRows()
		 */
		protected virtual Integer getQueryRows() {
			return System.Limits.getQueryRows();
		}

		/**
		 * @description Throws where the platform would, with its wording, ex: "Too many SOQL queries: 101"
		 * @param limitName The limit's name, ex: SOQL queries
		 * @param usage The usage the operation would reach
		 * @param maximum The limit
		 * @throws DatabaseLayer.LimitException When the usage exceeds the limit
		 */
		private void checkLimit(String limitName, Integer usage, Integer maximum) {
			if (usage > maximum) {
				String message = 'Too many ' + limitName + ': ' + usage;
				DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
				throw error;
			}
		}
	}

	/**
	 * @description Utility for describing objects and fields the way SOQL reads them.
	 */
	public class Schema {
		/** @description Each object's lookups by relationship name, since indexing them describes every field **/
		private final Map<String, Map<String, SObjectField>> lookupsByObject;
		/** @description Each object's describe by lower-cased name, since query building describes each path step **/
		private final Map<String, DescribeSObjectResult> objectsByName;
		/** @description The object SOQL resolves a name-pointing lookup to, ex: Case.Owner **/
		private final String polymorphicEntity;
		/** @description Objects SOQL resolves their name-pointing lookups to, ex: ObjectPermissions.Parent **/
		private final Set<String> selfResolvingEntities;

		/**
		 * @description Private, so only this file constructs it
		 */
		private Schema() {
			this.lookupsByObject = new Map<String, Map<String, SObjectField>>{};
			this.objectsByName = new Map<String, DescribeSObjectResult>{};
			this.polymorphicEntity = 'Name';
			this.selfResolvingEntities = new Set<String>{ 'LegalEntity', 'PermissionSet' };
		}

		/**
		 * @description Lightning only shows an AuraHandledException's message, so editors that call this show the reason
		 * @param objectApiName The object to describe
		 * @return The object's fields
		 * @throws System.AuraHandledException When the object doesn't exist
		 */
		public List<SObjectField> describeFields(String objectApiName) {
			try {
				DescribeSObjectResult objectDescribe = this.describeObject(objectApiName);
				return objectDescribe?.fields?.getMap()?.values();
			} catch (System.InvalidParameterValueException error) {
				String message = error?.getMessage();
				throw new System.AuraHandledException(message);
			}
		}

		/**
		 * @description Describes an object, once per object per transaction
		 * @param objectApiName The object's API name
		 * @return The object's describe
		 * @throws System.InvalidParameterValueException When the object doesn't exist
		 */
		public DescribeSObjectResult describeObject(String objectApiName) {
			String key = objectApiName?.toLowerCase();
			DescribeSObjectResult objectDescribe = this.objectsByName?.get(key) ?? this.describeByName(objectApiName);
			this.objectsByName?.put(key, objectDescribe);
			return objectDescribe;
		}

		/**
		 * @description Describes an object, DEFERRED so its fields are only described once read
		 * @param objectApiName The object's API name
		 * @return The object's describe
		 * @throws System.InvalidParameterValueException When the object doesn't exist
		 */
		private DescribeSObjectResult describeByName(String objectApiName) {
			List<String> objectApiNames = new List<String>{ objectApiName };
			// This class's name hides the Schema namespace's methods
			List<DescribeSObjectResult> objects = System.Schema.describeSObjects(
				objectApiNames,
				SObjectDescribeOptions.DEFERRED
			);
			return objects?.get(0);
		}

		/**
		 * @description Describes an object by its token, DEFERRED so its fields are only described once read
		 * @param objectType The object
		 * @return The object's describe, or null without an object
		 */
		public DescribeSObjectResult describeObject(SObjectType objectType) {
			return objectType?.getDescribe(SObjectDescribeOptions.DEFERRED);
		}

		/**
		 * @description Finds an object's lookup by its relationship name, ex: Contact.AccountId for "Account"
		 * @param objectDescribe The object holding the lookup
		 * @param relationshipName The relationship name, in any case
		 * @return The lookup, or null when the object has no relationship by that name
		 */
		public SObjectField findLookup(DescribeSObjectResult objectDescribe, String relationshipName) {
			Map<String, SObjectField> lookups = this.mapLookups(objectDescribe);
			String key = relationshipName?.toLowerCase();
			return lookups?.get(key);
		}

		/**
		 * @description Maps an object's lookups by relationship name, once per object per transaction
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> mapLookups(DescribeSObjectResult objectDescribe) {
			String objectName = objectDescribe?.getName();
			Map<String, SObjectField> lookups = this.lookupsByObject?.get(objectName) ??
				this.indexLookups(objectDescribe);
			this.lookupsByObject?.put(objectName, lookups);
			return lookups;
		}

		/**
		 * @description Indexes an object's lookups by relationship name, describing each of its fields
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> indexLookups(DescribeSObjectResult objectDescribe) {
			Map<String, SObjectField> lookups = new Map<String, SObjectField>{};
			List<SObjectField> fields = objectDescribe?.fields?.getMap()?.values() ?? new List<SObjectField>{};
			for (SObjectField field : fields) {
				String key = field?.getDescribe()?.getRelationshipName()?.toLowerCase();
				if (key != null) {
					lookups?.put(key, field);
				}
			}
			return lookups;
		}

		/**
		 * @description Follows relationships from an object to the lookups that reach a parent, ex: Contact.AccountId,
		 * then Account.OwnerId, for "Account.Owner" from Contact
		 * @param objectDescribe The object the path starts from
		 * @param relationshipPath Relationship names joined by dots, in any case
		 * @return The lookups, in order; empty for a blank path, the object itself
		 * @throws System.IllegalArgumentException When the path names a relationship that doesn't exist
		 */
		public List<SObjectField> findLookups(DescribeSObjectResult objectDescribe, String relationshipPath) {
			List<String> relationshipNames = String.isBlank(relationshipPath)
				? new List<String>{}
				: relationshipPath.split('\\.');
			List<SObjectField> lookups = new List<SObjectField>{};
			SObjectField lookup;
			for (String relationshipName : relationshipNames) {
				// Each step's object is the previous lookup's parent, so the path's last parent is never described
				DescribeSObjectResult child = (lookup == null) ? objectDescribe : this.describeParent(lookup);
				lookup = this.findRequiredLookup(child, relationshipName, relationshipPath);
				lookups?.add(lookup);
			}
			return lookups;
		}

		/**
		 * @description Names the object SOQL resolves a lookup's relationship to. A name-pointing lookup, ex: Case.OwnerId
		 * or AccountHistory.CreatedById, resolves to the Name object, the only one whose fields SOQL allows on it without
		 * TYPEOF, unless it points only to an object in selfResolvingEntities. Other lookups resolve to their first
		 * object, even with several, ex: Document.FolderId to Folder
		 * @param lookup The lookup's describe
		 * @return The object's name, or null for a field that isn't a lookup
		 */
		public String toEntityName(DescribeFieldResult lookup) {
			List<SObjectType> parentTypes = lookup?.getReferenceTo();
			String firstParent = parentTypes?.isEmpty() == false ? parentTypes?.get(0)?.toString() : null;
			// Apex's describe can't tell these apart; probing every target type in an org found only these
			Boolean isSelfResolving = parentTypes?.size() == 1 && this.selfResolvingEntities?.contains(firstParent);
			Boolean isPolymorphic = lookup?.isNamePointing() == true && isSelfResolving == false;
			return isPolymorphic ? this.polymorphicEntity : firstParent;
		}

		/**
		 * @description Describes the object SOQL resolves a lookup to, per {@link toEntityName}
		 * @param lookup The lookup
		 * @return The parent object's describe
		 */
		public DescribeSObjectResult describeParent(SObjectField lookup) {
			DescribeFieldResult lookupDescribe = lookup?.getDescribe();
			String parentName = this.toEntityName(lookupDescribe);
			return this.describeObject(parentName);
		}

		/**
		 * @description Finds one step of a relationship path
		 * @param child The object holding the lookup
		 * @param relationshipName The relationship name
		 * @param relationshipPath The whole path, for the error
		 * @return The lookup
		 * @throws System.IllegalArgumentException When the object has no relationship by that name
		 */
		private SObjectField findRequiredLookup(
			DescribeSObjectResult child,
			String relationshipName,
			String relationshipPath
		) {
			SObjectField lookup = this.findLookup(child, relationshipName);
			if (lookup == null) {
				String objectName = child?.getName();
				throw new IllegalArgumentException('Invalid relationship for ' + objectName + ': ' + relationshipPath);
			}
			return lookup;
		}
	}

	/**
	 * @description Utility for working with SObject instances and performing common transformations.
	 */
	public class SObjects {
		@SuppressWarnings('PMD.EmptyStatementBlock')
		private SObjects() {
			// Don't allow construction outside of this file
		}

		/**
		 * @description Converts a collection of record IDs into a list of SObject instances with those IDs.
		 * @param recordIds The collection of record IDs to convert
		 * @return List of SObject instances with the provided IDs
		 */
		public List<SObject> newSObjects(Iterable<Id> recordIds) {
			// Converts a List<Id> into a List<SObject> with those Ids:
			List<SObject> records = new List<SObject>();
			for (Id recordId : recordIds) {
				SObject record = recordId?.getSObjectType()?.newSObject(recordId);
				records?.add(record);
			}
			return records;
		}

		/**
		 * @description Converts a single record ID into an SObject instance with that ID.
		 * @param recordId The record ID to convert
		 * @return SObject instance with the provided ID
		 */
		public SObject newSObject(Id recordId) {
			return this.newSObjects(new List<Id>{ recordId })?.get(0);
		}
	}

	private class CachedDescribe {
		// Object used to map & cache Schema.ChildRelationships by their lookup field.
		// Useful since the operation to retrieve Schema.ChildRelationships from an object can be expensive,
		// and Salesforce's built in Schema caching mechanism doesn't seem to handle this.
		// Note: In the future, consider upgrading this to use actual System.Cache.
		private Map<SObjectField, Schema.ChildRelationship> relationshipMap;

		/**
		 * @description Constructor that initializes the cached relationships for the specified object type.
		 * @param objectType The SObject type to cache relationships for
		 */
		public CachedDescribe(SObjectType objectType) {
			this.mapRelationships(objectType);
		}

		/**
		 * @description Retrieves the cached child relationship for the specified field.
		 * @param field The SObjectField to get the relationship for
		 * @return The corresponding Schema.ChildRelationship or null if not found
		 */
		public Schema.ChildRelationship get(SObjectField field) {
			return this.relationshipMap?.get(field);
		}

		private List<Schema.ChildRelationship> getRelationshipList(SObjectType objectType) {
			DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(objectType);
			return objectDescribe?.getChildRelationships() ?? new List<Schema.ChildRelationship>{};
		}

		private void mapRelationships(SObjectType objectType) {
			this.relationshipMap = new Map<SObjectField, Schema.ChildRelationship>();
			for (Schema.ChildRelationship relationship : this.getRelationshipList(objectType)) {
				SObjectField field = relationship?.getField();
				this.relationshipMap?.put(field, relationship);
			}
		}
	}
}
