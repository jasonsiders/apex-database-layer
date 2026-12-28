/** @description Framework helpers, grouped under properties that read like a namespace, ex: Utils.Schema */
public without sharing class DatabaseLayerUtils {
	// **** CONSTANTS **** //
	/**
	 * @description Matches SOQL's date literal grammar: the fixed keywords, plus the parameterized <LITERAL>:<n> forms
	 * Per "Date Formats and Date Literals" in the SOQL and SOSL Reference
	 */
	private static final Pattern DATE_LITERAL_PATTERN = Pattern.compile(
		'(?i)^(YESTERDAY|TODAY|TOMORROW|(LAST|THIS|NEXT)_(WEEK|MONTH|QUARTER|YEAR|FISCAL_QUARTER|FISCAL_YEAR)|' +
			'(LAST|NEXT)_90_DAYS|(LAST_N|NEXT_N)_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS):\\d+|' +
			'N_(DAYS|WEEKS|MONTHS|QUARTERS|YEARS|FISCAL_QUARTERS|FISCAL_YEARS)_AGO:\\d+)$'
	);
	/** @description Each limit's name, as the platform's System.LimitException message words it */
	private static final Map<DatabaseLayer.GovernorLimit, String> LIMIT_NAMES = new Map<DatabaseLayer.GovernorLimit, String>{
		DatabaseLayer.GovernorLimit.AGGREGATE_QUERIES => 'aggregate queries',
		DatabaseLayer.GovernorLimit.DML_ROWS => 'DML rows',
		DatabaseLayer.GovernorLimit.DML_STATEMENTS => 'DML statements',
		DatabaseLayer.GovernorLimit.EMAIL_INVOCATIONS => 'Email Invocations',
		DatabaseLayer.GovernorLimit.FETCH_CALLS_ON_APEX_CURSOR => 'fetch calls on Apex cursors',
		DatabaseLayer.GovernorLimit.QUERIES => 'SOQL queries',
		DatabaseLayer.GovernorLimit.QUERY_ROWS => 'query rows'
	};

	// **** PUBLIC **** //
	/** @description Utility for converting System.AccessLevel to and from its name */
	public final DatabaseLayerUtils.AccessLevels AccessLevels { get; private set; }
	/** @description Utility for managing Schema.ChildRelationship objects */
	public final DatabaseLayerUtils.ChildRelationships ChildRelationships { get; private set; }
	/**
	 * @description Checks the transaction's governor limits before an operation spends them
	 * Tests replace it to fake a spent budget
	 */
	@TestVisible
	public DatabaseLayerUtils.Limits Limits { get; private set; }
	/** @description Utility for describing objects and fields the way SOQL reads them */
	public final DatabaseLayerUtils.Schema Schema { get; private set; }
	/** @description Utility for working with SObject instances */
	public DatabaseLayerUtils.SObjects SObjects { get; private set; }

	/**
	 * @description Takes the factory, which only DatabaseLayer has, so callers go through DatabaseLayer.Utils
	 * @param factory The DatabaseLayer factory instance
	 */
	public DatabaseLayerUtils(DatabaseLayer factory) {
		this.AccessLevels = new DatabaseLayerUtils.AccessLevels();
		this.ChildRelationships = new DatabaseLayerUtils.ChildRelationships();
		this.Limits = new DatabaseLayerUtils.Limits();
		this.Schema = new DatabaseLayerUtils.Schema();
		this.SObjects = new DatabaseLayerUtils.SObjects();
	}

	/**
	 * @description Retrieves the value of a named DatabaseLayerParameter__mdt record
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

	/** @description Clears the cached DatabaseLayerParameter__mdt values, so the next read reads them again */
	public void resetParameters() {
		this.parameters = null;
	}

	// **** PRIVATE **** //
	/** @description DatabaseLayerParameter__mdt values by DeveloperName, loaded on first read */
	private Map<String, String> parameters {
		get {
			this.parameters = this.parameters ?? this.loadParameters();
			return this.parameters;
		}
		private set;
	}

	/**
	 * @description Reads every DatabaseLayerParameter__mdt through DatabaseLayer.Cmdt, so tests can mock them
	 * @return Each parameter's value, by DeveloperName
	 */
	private Map<String, String> loadParameters() {
		Map<String, SObject> parametersByName = DatabaseLayer.Cmdt
			?.ofType(DatabaseLayerParameter__mdt.SObjectType)
			?.getAll();
		List<SObject> records = parametersByName?.values() ?? new List<SObject>{};
		return this.mapParameterValues(records);
	}

	/**
	 * @description Maps parameter records to their values
	 * @param records The DatabaseLayerParameter__mdt records
	 * @return Each parameter's value, by DeveloperName
	 */
	private Map<String, String> mapParameterValues(List<SObject> records) {
		Map<String, String> valuesByName = new Map<String, String>{};
		for (SObject record : records) {
			DatabaseLayerParameter__mdt parameter = (DatabaseLayerParameter__mdt) record;
			valuesByName?.put(parameter.DeveloperName, parameter.Value__c);
		}
		return valuesByName;
	}

	// **** INNER TYPES **** //
	/**
	 * @description Converts System.AccessLevel to and from its name, since it has no name() and doesn't serialize
	 * Flow inputs and JSON output use the name
	 */
	public class AccessLevels {
		/** @description Flows pass access levels as text, so each valid value maps to its System.AccessLevel */
		private final Map<String, System.AccessLevel> levelsByName;

		/** @description Private, so only this file constructs it */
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
		 * @description Blank runs in the safer USER_MODE
		 * Anything else must name an access level exactly, so a typo fails instead of running in another mode
		 * @param name The access level's name, ex: from a flow input
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value isn't blank, USER_MODE, or SYSTEM_MODE
		 */
		public System.AccessLevel parse(String name) {
			String levelName = String.isBlank(name) ? 'USER_MODE' : name;
			System.AccessLevel level = this.levelsByName?.get(levelName);
			if (level != null) {
				return level;
			} else {
				String message = 'Invalid access level: ' + levelName;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description Like {@link parse}, but SYSTEM_MODE needs an opt-in, since it ignores object and field security
		 * Anyone with access to a flow action's class can call it through the REST API
		 * @param name The access level's name, ex: from a flow input
		 * @param parameterName The DatabaseLayerParameter__mdt that must be "true" to allow SYSTEM_MODE
		 * @return The matching System.AccessLevel
		 * @throws System.IllegalArgumentException When the value isn't valid, or is SYSTEM_MODE without the opt-in
		 */
		public System.AccessLevel parseOptedIn(String name, String parameterName) {
			System.AccessLevel level = this.parse(name);
			Boolean isOptedIn = DatabaseLayer.Utils?.isParameterEnabled(parameterName) == true;
			if (level != System.AccessLevel.SYSTEM_MODE || isOptedIn) {
				return level;
			} else {
				String message =
					'SYSTEM_MODE is off in this org: set the ' +
					parameterName +
					' Database Layer Parameter to "true"';
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}
	}

	/** @description Finds the child relationship behind a lookup, caching each parent's, since describing is slow */
	public class ChildRelationships {
		/** @description Each parent object's child relationships, by object */
		@TestVisible
		private Map<SObjectType, DatabaseLayerUtils.CachedDescribe> describes;

		/** @description Private, so only this file constructs it */
		private ChildRelationships() {
			this.describes = new Map<SObjectType, DatabaseLayerUtils.CachedDescribe>{};
		}

		/**
		 * @description Retrieves the child relationship for a lookup field on a specific parent object type
		 * @param lookupField The lookup field to find the relationship for
		 * @param referenceTo The parent SObject type
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField, SObjectType referenceTo) {
			return this.getDescribeFromCache(referenceTo)?.get(lookupField);
		}

		/**
		 * @description Retrieves the child relationship for a non-polymorphic lookup field
		 * @param lookupField The lookup field to find the relationship for
		 * @return The corresponding Schema.ChildRelationship
		 */
		public Schema.ChildRelationship getChildRelationshipFrom(SObjectField lookupField) {
			List<SObjectType> references = lookupField?.getDescribe()?.getReferenceTo();
			// Polymorphic lookups, ex: Task.WhatId, reference several objects; this takes the first
			SObjectType referenceTo = references?.isEmpty() == false ? references?.get(0) : null;
			return this.getChildRelationshipFrom(lookupField, referenceTo);
		}

		/**
		 * @description Describes an object's child relationships, once per object per transaction
		 * @param objectType The parent object
		 * @return The object's child relationships, by lookup field
		 */
		private DatabaseLayerUtils.CachedDescribe getDescribeFromCache(SObjectType objectType) {
			DatabaseLayerUtils.CachedDescribe describe = this.describes?.get(objectType) ??
				new DatabaseLayerUtils.CachedDescribe(objectType);
			this.describes?.put(objectType, describe);
			return describe;
		}
	}

	/**
	 * @description Throws a catchable {@link DatabaseLayer.LimitException} before an operation exceeds a governor limit
	 * MockDatabase.Limits.simulate() extends it to check and record simulated usage instead
	 */
	public virtual class Limits {
		/**
		 * @description Checks that an operation's spend of a governor limit fits the budget
		 * Callers check each limit an operation spends, then spend each once the operation passes every check
		 * @param governorLimit The limit the operation spends
		 * @param amount How much of the limit the operation spends
		 * @throws DatabaseLayer.LimitException When the operation would exceed the limit
		 */
		public void check(DatabaseLayer.GovernorLimit governorLimit, Integer amount) {
			Integer usage = this.getUsage(governorLimit) + amount;
			Integer maximum = this.getMaximum(governorLimit);
			if (usage > maximum) {
				this.throwLimitException(governorLimit, usage);
			}
		}

		/**
		 * @description Records an operation's spend of a governor limit, once it passes every check
		 * Simulated limits record it; the platform records real usage itself
		 * @param governorLimit The limit the operation spends
		 * @param amount How much of the limit the operation spends
		 */
		public virtual void spend(DatabaseLayer.GovernorLimit governorLimit, Integer amount) {
			// The platform records real usage itself
		}

		/**
		 * @description How much of a governor limit the transaction has spent
		 * @param governorLimit The limit
		 * @return The platform's usage, ex: System.Limits.getQueries()
		 */
		protected virtual Integer getUsage(DatabaseLayer.GovernorLimit governorLimit) {
			Integer usage;
			switch on governorLimit {
				when AGGREGATE_QUERIES {
					usage = System.Limits.getAggregateQueries();
				}
				when DML_ROWS {
					usage = System.Limits.getDmlRows();
				}
				when DML_STATEMENTS {
					usage = System.Limits.getDmlStatements();
				}
				when EMAIL_INVOCATIONS {
					usage = System.Limits.getEmailInvocations();
				}
				when FETCH_CALLS_ON_APEX_CURSOR {
					usage = System.Limits.getFetchCallsOnApexCursor();
				}
				when QUERIES {
					usage = System.Limits.getQueries();
				}
				when QUERY_ROWS {
					usage = System.Limits.getQueryRows();
				}
			}
			return usage;
		}

		/**
		 * @description The most of a governor limit the transaction can spend
		 * @param governorLimit The limit
		 * @return The platform's limit, ex: System.Limits.getLimitQueries()
		 */
		private Integer getMaximum(DatabaseLayer.GovernorLimit governorLimit) {
			Integer maximum;
			switch on governorLimit {
				when AGGREGATE_QUERIES {
					maximum = System.Limits.getLimitAggregateQueries();
				}
				when DML_ROWS {
					maximum = System.Limits.getLimitDmlRows();
				}
				when DML_STATEMENTS {
					maximum = System.Limits.getLimitDmlStatements();
				}
				when EMAIL_INVOCATIONS {
					maximum = System.Limits.getLimitEmailInvocations();
				}
				when FETCH_CALLS_ON_APEX_CURSOR {
					maximum = System.Limits.getLimitFetchCallsOnApexCursor();
				}
				when QUERIES {
					maximum = System.Limits.getLimitQueries();
				}
				when QUERY_ROWS {
					maximum = System.Limits.getLimitQueryRows();
				}
			}
			return maximum;
		}

		/**
		 * @description Throws with the platform's wording, ex: "Too many SOQL queries: 101"
		 * @param governorLimit The limit the operation would exceed
		 * @param usage The usage the operation would reach
		 * @throws DatabaseLayer.LimitException Always
		 */
		private void throwLimitException(DatabaseLayer.GovernorLimit governorLimit, Integer usage) {
			String limitName = DatabaseLayerUtils.LIMIT_NAMES?.get(governorLimit);
			String message = 'Too many ' + limitName + ': ' + usage;
			DatabaseLayer.LimitException error = new DatabaseLayer.LimitException(message);
			throw error;
		}
	}

	/** @description Describes objects and fields the way SOQL reads them, caching each describe per transaction */
	public class Schema {
		/** @description Each object's lookups by relationship name, since indexing them describes every field */
		private final Map<String, Map<String, SObjectField>> lookupsByObject;
		/** @description Each object's describe by lower-cased name, since query building describes each path step */
		private final Map<String, DescribeSObjectResult> objectsByName;
		/** @description The object SOQL resolves a name-pointing lookup to, ex: Case.Owner */
		private final String polymorphicEntity;
		/** @description Objects SOQL resolves their name-pointing lookups to, ex: ObjectPermissions.Parent */
		private final Set<String> selfResolvingEntities;

		/** @description Private, so only this file constructs it */
		private Schema() {
			this.lookupsByObject = new Map<String, Map<String, SObjectField>>{};
			this.objectsByName = new Map<String, DescribeSObjectResult>{};
			this.polymorphicEntity = 'Name';
			this.selfResolvingEntities = new Set<String>{ 'LegalEntity', 'PermissionSet' };
		}

		/**
		 * @description Lightning shows only an AuraHandledException's message, so editors calling this show the reason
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
				System.AuraHandledException auraError = new System.AuraHandledException(message);
				throw auraError;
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
			Map<String, SObjectField> lookupsByName = this.mapLookups(objectDescribe);
			String key = relationshipName?.toLowerCase();
			return lookupsByName?.get(key);
		}

		/**
		 * @description Follows a relationship path from an object to the lookups along it
		 * ex: Contact.AccountId, then Account.OwnerId, for "Account.Owner" from Contact
		 * @param objectDescribe The object the path starts from
		 * @param relationshipPath Relationship names joined by dots, in any case
		 * @return The lookups, in order; empty for a blank path, the object itself
		 * @throws System.IllegalArgumentException When the path names a relationship that doesn't exist
		 */
		public List<SObjectField> findLookups(DescribeSObjectResult objectDescribe, String relationshipPath) {
			List<String> relationshipNames = String.isBlank(relationshipPath)
				? new List<String>{}
				: relationshipPath?.split('\\.');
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
		 * @description A lookup resolves to its first object, even with several, ex: Document.FolderId to Folder
		 * A name-pointing lookup, ex: Case.OwnerId, resolves to Name, the only object SOQL reads without TYPEOF
		 * @param lookupDescribe The lookup's describe
		 * @return The object's name, or null for a field that isn't a lookup
		 */
		public String toEntityName(DescribeFieldResult lookupDescribe) {
			List<SObjectType> parentTypes = lookupDescribe?.getReferenceTo();
			String firstParent = parentTypes?.isEmpty() == false ? parentTypes?.get(0)?.toString() : null;
			// Apex's describe can't tell these apart; probing every target type in an org found only these
			Boolean isSelfResolving = parentTypes?.size() == 1 && this.selfResolvingEntities?.contains(firstParent);
			Boolean isPolymorphic = lookupDescribe?.isNamePointing() == true && isSelfResolving == false;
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
		 * @description Maps an object's lookups by relationship name, once per object per transaction
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> mapLookups(DescribeSObjectResult objectDescribe) {
			String objectName = objectDescribe?.getName();
			Map<String, SObjectField> lookupsByName = this.lookupsByObject?.get(objectName) ??
				this.indexLookups(objectDescribe);
			this.lookupsByObject?.put(objectName, lookupsByName);
			return lookupsByName;
		}

		/**
		 * @description Indexes an object's lookups by relationship name, describing each of its fields
		 * @param objectDescribe The object holding the lookups
		 * @return The lookups, by lower-cased relationship name
		 */
		private Map<String, SObjectField> indexLookups(DescribeSObjectResult objectDescribe) {
			Map<String, SObjectField> lookupsByName = new Map<String, SObjectField>{};
			List<SObjectField> fields = objectDescribe?.fields?.getMap()?.values() ?? new List<SObjectField>{};
			for (SObjectField field : fields) {
				this.indexLookup(lookupsByName, field);
			}
			return lookupsByName;
		}

		/**
		 * @description Skips fields without a relationship name, which aren't lookups
		 * @param lookupsByName The lookups indexed so far, by lower-cased relationship name
		 * @param field The field to index
		 */
		private void indexLookup(Map<String, SObjectField> lookupsByName, SObjectField field) {
			String key = field?.getDescribe()?.getRelationshipName()?.toLowerCase();
			if (key != null) {
				lookupsByName?.put(key, field);
			}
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
			if (lookup != null) {
				return lookup;
			} else {
				String objectName = child?.getName();
				String message = 'Invalid relationship for ' + objectName + ': ' + relationshipPath;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}
	}

	/** @description Builds SObjects from record Ids, ex: to pass Ids where an API takes records */
	public class SObjects {
		/** @description Private, so only this file constructs it */
		private SObjects() {
		}

		/**
		 * @description Converts a collection of record IDs into a list of SObject instances with those IDs
		 * @param recordIds The collection of record IDs to convert
		 * @return List of SObject instances with the provided IDs
		 */
		public List<SObject> newSObjects(Iterable<Id> recordIds) {
			List<SObject> records = new List<SObject>{};
			for (Id recordId : recordIds) {
				SObject record = recordId?.getSObjectType()?.newSObject(recordId);
				records?.add(record);
			}
			return records;
		}

		/**
		 * @description Converts a single record ID into an SObject instance with that ID
		 * @param recordId The record ID to convert
		 * @return SObject instance with the provided ID
		 */
		public SObject newSObject(Id recordId) {
			List<Id> recordIds = new List<Id>{ recordId };
			return this.newSObjects(recordIds)?.get(0);
		}
	}

	/**
	 * @description One object's child relationships by lookup field
	 * Cached, since the platform doesn't cache child relationship describes
	 */
	private class CachedDescribe {
		/** @description The object's child relationships, by the lookup field each one uses */
		private Map<SObjectField, Schema.ChildRelationship> relationshipsByField;

		/**
		 * @description Describes the object's child relationships once, for every later read
		 * @param objectType The SObject type to cache relationships for
		 */
		public CachedDescribe(SObjectType objectType) {
			this.relationshipsByField = new Map<SObjectField, Schema.ChildRelationship>{};
			this.addRelationships(objectType);
		}

		/**
		 * @description Retrieves the cached child relationship for the specified field
		 * @param field The SObjectField to get the relationship for
		 * @return The corresponding Schema.ChildRelationship or null if not found
		 */
		public Schema.ChildRelationship get(SObjectField field) {
			return this.relationshipsByField?.get(field);
		}

		/**
		 * @description Maps an object's child relationships by the lookup field each one uses
		 * @param objectType The parent object
		 */
		private void addRelationships(SObjectType objectType) {
			List<Schema.ChildRelationship> relationships = this.describeRelationships(objectType);
			for (Schema.ChildRelationship relationship : relationships) {
				SObjectField field = relationship?.getField();
				this.relationshipsByField?.put(field, relationship);
			}
		}

		/**
		 * @description Describes an object's child relationships
		 * @param objectType The parent object
		 * @return The child relationships, or an empty list without an object
		 */
		private List<Schema.ChildRelationship> describeRelationships(SObjectType objectType) {
			DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(objectType);
			return objectDescribe?.getChildRelationships() ?? new List<Schema.ChildRelationship>{};
		}
	}
}
