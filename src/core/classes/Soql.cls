/**
 * @description Builds and runs SOQL queries through a fluent builder that tests can mock
 * Plugins can process each query before and after it runs, and when it fails
 */
global inherited sharing virtual class Soql extends Soql.Builder {
	// **** CONSTANTS **** //
	/** @description Renders `=` */
	global static final Operator EQUALS = new Soql.Operator('=');
	/** @description Renders `!=` */
	global static final Operator NOT_EQUALS = new Soql.Operator('!=');
	/** @description Renders `IN`, for a collection, a bind, or a Soql.InnerQuery */
	global static final Operator IN_COLLECTION = new Soql.Operator('IN');
	/** @description Renders `NOT IN`, for a collection, a bind, or a Soql.InnerQuery */
	global static final Operator NOT_IN_COLLECTION = new Soql.Operator('NOT IN');
	/** @description Renders `>` */
	global static final Operator GREATER_THAN = new Soql.Operator('>');
	/** @description Renders `>=` */
	global static final Operator GREATER_OR_EQUAL = new Soql.Operator('>=');
	/** @description Renders `<` */
	global static final Operator LESS_THAN = new Soql.Operator('<');
	/** @description Renders `<=` */
	global static final Operator LESS_OR_EQUAL = new Soql.Operator('<=');
	/** @description Renders `LIKE 'value%'`, with the value's wildcards escaped */
	global static final Operator STARTS_WITH = new Soql.StartsWithOperator('LIKE');
	/** @description Renders `NOT LIKE 'value%'`, with the value's wildcards escaped */
	global static final Operator NOT_STARTS_WITH = new Soql.StartsWithOperator('NOT LIKE');
	/** @description Renders `LIKE '%value'`, with the value's wildcards escaped */
	global static final Operator ENDS_WITH = new Soql.EndsWithOperator('LIKE');
	/** @description Renders `NOT LIKE '%value'`, with the value's wildcards escaped */
	global static final Operator NOT_ENDS_WITH = new Soql.EndsWithOperator('NOT LIKE');
	/** @description Renders `LIKE '%value%'`, with the value's wildcards escaped */
	global static final Operator CONTAINS = new Soql.ContainsOperator('LIKE');
	/** @description Renders `NOT LIKE '%value%'`, with the value's wildcards escaped */
	global static final Operator NOT_CONTAINS = new Soql.ContainsOperator('NOT LIKE');
	/**
	 * @description A bare bind name, ex: `:name`, the only String that SoqlQuoteAllStrings leaves unquoted
	 * It starts with a letter, as an Apex variable name does
	 */
	private static final Pattern BIND_NAME = Pattern.compile(':[A-Za-z]\\w*');
	/** @description A whole DateTime value, ex: `2024-01-01T00:00:00Z`, so text after one can't go in unquoted */
	private static final Pattern DATE_TIME = Pattern.compile(
		'[1-9]\\d{3}-(0[1-9]|1[0-2])-(0[1-9]|[12]\\d|3[01])T\\d{2}:\\d{2}:\\d{2}(\\.\\d+)?(Z|[+-]\\d{2}:\\d{2})'
	);
	/** @description The field every query selects by default, unless its object rejects it */
	private static final String ID_REFERENCE = 'Id';
	/**
	 * @description Objects that reject Id in SELECT, so their queries skip the default Id
	 * Lowercase, since SOQL ignores case
	 */
	private static final Set<String> ID_REJECTING_OBJECTS = new Set<String>{
		UserRecordAccess.SObjectType.toString().toLowerCase()
	};
	/** @description The DatabaseLayerParameter__mdt record that opts in to quoting every String but a bind */
	private static final String QUOTE_ALL_STRINGS_PARAMETER = 'SoqlQuoteAllStrings';
	/** @description A subquery anywhere in a SELECT clause written as text, ex: `Name, (SELECT Id FROM Contacts)` */
	private static final Pattern SUBQUERY = Pattern.compile('(?i)\\(\\s*SELECT\\s');
	/**
	 * @description A semi-join in a WHERE clause, ex: `Id IN (SELECT ContactId FROM Case)`
	 * It spends no aggregate query, unlike a subquery in a SELECT clause
	 */
	private static final Pattern SEMI_JOIN = Pattern.compile('(?i)\\bIN\\s*\\(\\s*SELECT\\s');

	// **** PUBLIC **** //
	/**
	 * @description Builds date literals that take a number, ex: `last(30, Soql.DateUnit.DAYS)` renders `LAST_N_DAYS:30`
	 * A static property, so callers write `Soql.RelativeDate.last(...)`: inner classes can't have static methods
	 */
	global static Soql.RelativeDateFactory RelativeDate {
		get {
			return new Soql.RelativeDateFactory();
		}
	}
	/** @description Names this query, so a mock can match it */
	global String identifier { get; private set; }

	/**
	 * @description Lets DatabaseLayer build a real query; the factory is unused
	 * @param factory The DatabaseLayer factory instance
	 */
	public Soql(DatabaseLayer factory) {
		this();
	}

	/** @description Protected constructor for Soql instance initialization */
	protected Soql() {
		super();
	}

	/**
	 * @description String-based constructor: parse raw SOQL into builder state
	 * @param queryString The raw SOQL query string to parse
	 */
	public Soql(String queryString) {
		super();
		new SoqlParser().parse(this, queryString);
	}

	/**
	 * @description Executes an aggregate query and returns mockable AggregateResult wrappers
	 * @return List of Soql.AggregateResult objects wrapping Schema.AggregateResult
	 */
	global List<Soql.AggregateResult> aggregateQuery() {
		return (List<Soql.AggregateResult>) this.initRequest(Soql.Operation.AGGREGATE_QUERY)?.process();
	}

	/**
	 * @description Executes a COUNT() query and returns the number of matching records
	 * @return Integer count of matching records
	 */
	global Integer countQuery() {
		return (Integer) this.initRequest(Soql.Operation.COUNT_QUERY)?.process();
	}

	/**
	 * @description Returns query results as a mockable Cursor wrapper
	 * @return Soql.Cursor object wrapping Database.Cursor
	 */
	global Soql.Cursor getCursor() {
		return (Soql.Cursor) this.initRequest(Soql.Operation.GET_CURSOR)?.process();
	}

	/**
	 * @description Returns query results as a mockable QueryLocator wrapper for batch processing
	 * @return Soql.QueryLocator object wrapping Database.QueryLocator
	 */
	global Soql.QueryLocator getQueryLocator() {
		return (Soql.QueryLocator) this.initRequest(Soql.Operation.GET_QUERY_LOCATOR)?.process();
	}

	/**
	 * @description Executes the SOQL query and returns matching records
	 * @return List of SObject records matching the query criteria
	 */
	global List<SObject> query() {
		return (List<SObject>) this.initRequest(Soql.Operation.QUERY)?.process();
	}

	/**
	 * @description Executes the query and deserializes results to the specified type
	 * @param returnType The type to deserialize query results into
	 * @return Query results deserialized as the specified type
	 */
	global Object query(Type returnType) {
		Object result = this.initRequest(Soql.Operation.QUERY)?.process();
		String serialized = JSON.serialize(result);
		return JSON.deserialize(serialized, returnType);
	}

	/**
	 * @description Returns `Map<Id, SObject>`, since Apex can't cast a generic Map to `Map<Id, User>` at runtime
	 * For a typed map, use `new Map<Id, User>((List<User>) soql.query())`
	 * @return Map of SObject records matching the query criteria, grouped by their Id
	 */
	global Map<Id, SObject> queryAndMap() {
		List<SObject> records = this.query();
		return new Map<Id, SObject>(records);
	}

	/**
	 * @description Executes the query and returns only the first matching record
	 * @return First SObject matching the query criteria, or null if no matches
	 */
	global SObject queryFirst() {
		Integer originalLimit = this.rowLimit;
		try {
			this.setRowLimit(1);
			List<SObject> results = this.query();
			return results?.isEmpty() == false ? results?.get(0) : null;
		} catch (Exception error) {
			throw error;
		} finally {
			// Restore the caller's limit even when the query fails, ex: on a caught DatabaseLayer.LimitException
			this.setRowLimit(originalLimit);
		}
	}

	/**
	 * @description Sets an identifier for this query that can be referenced in mocks
	 * @param identifier Unique identifier for this query instance
	 * @return This Soql instance for method chaining
	 */
	global Soql setQueryIdentifier(String identifier) {
		this.identifier = identifier;
		return this;
	}

	/**
	 * @description Initializes a SOQL request object for the specified operation
	 * @param operation The SOQL operation to perform
	 * @return A configured Soql.Request object
	 */
	protected virtual Soql.Request initRequest(Soql.Operation operation) {
		return new Soql.Request(this, operation);
	}

	// **** PRIVATE **** //
	/**
	 * @description COUNT() queries cannot select fields, so this builds one without changing the caller's SELECT clause
	 * @return The SOQL query string, with COUNT() as its only SELECT clause
	 */
	private String toCountQueryString() {
		String countClause = new Soql.Aggregation(Soql.Function.COUNT)?.toString();
		return this.buildQueryString(countClause);
	}

	// **** INNER TYPES **** //
	/**
	 * @description SOQL date literals that take no number, ex: `TODAY`
	 * For one that takes a number, ex: `LAST_N_DAYS:30`, use {@link Soql.RelativeDate}
	 */
	global enum DateLiteral {
		YESTERDAY,
		TODAY,
		TOMORROW,
		LAST_WEEK,
		THIS_WEEK,
		NEXT_WEEK,
		LAST_MONTH,
		THIS_MONTH,
		NEXT_MONTH,
		LAST_QUARTER,
		THIS_QUARTER,
		NEXT_QUARTER,
		LAST_YEAR,
		THIS_YEAR,
		NEXT_YEAR,
		LAST_FISCAL_QUARTER,
		THIS_FISCAL_QUARTER,
		NEXT_FISCAL_QUARTER,
		LAST_FISCAL_YEAR,
		THIS_FISCAL_YEAR,
		NEXT_FISCAL_YEAR,
		LAST_90_DAYS,
		NEXT_90_DAYS
	}

	/** @description The units a {@link Soql.RelativeDateLiteral} counts in */
	global enum DateUnit {
		DAYS,
		WEEKS,
		MONTHS,
		QUARTERS,
		YEARS,
		FISCAL_QUARTERS,
		FISCAL_YEARS
	}

	/** @description SOQL aggregate and date functions available for use in SELECT clauses */
	global enum Function {
		AVG,
		CALENDAR_MONTH,
		CALENDAR_QUARTER,
		CALENDAR_YEAR,
		COUNT,
		COUNT_DISTINCT,
		DAY_IN_MONTH,
		DAY_IN_WEEK,
		DAY_IN_YEAR,
		DAY_ONLY,
		FISCAL_MONTH,
		FISCAL_QUARTER,
		FISCAL_YEAR,
		FORMAT,
		HOUR_IN_DAY,
		MIN,
		MAX,
		SUM,
		WEEK_IN_MONTH,
		WEEK_IN_YEAR
	}

	/** @description Logical operators for combining criteria in WHERE clauses */
	global enum LogicType {
		ALL_CONDITIONS,
		ANY_CONDITIONS
	}

	/** @description Null ordering options for ORDER BY clauses */
	global enum NullOrder {
		NULLS_FIRST,
		NULLS_LAST
	}

	/** @description Types of SOQL operations that can be performed */
	global enum Operation {
		AGGREGATE_QUERY,
		COUNT_QUERY,
		GET_CURSOR,
		GET_QUERY_LOCATOR,
		QUERY
	}

	/** @description Row locking scopes for FOR UPDATE clauses */
	global enum Scope {
		// https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_using_scope.htm
		DELEGATED,
		EVERYTHING,
		MINE,
		MINE_AND_MY_GROUPS,
		MY_TERRITORY,
		MY_TEAM_TERRITORY,
		TEAM
	}

	/** @description Sort directions for ORDER BY clauses */
	global enum SortDirection {
		ASCENDING,
		DESCENDING
	}

	/** @description Usage types for FOR VIEW and FOR UPDATE clauses */
	global enum Usage {
		// https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_for_view.htm
		// https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_for_reference.htm
		// https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select_for_update.htm
		ALL_ROWS,
		FOR_VIEW,
		FOR_REFERENCE,
		FOR_UPDATE
	}

	/** @description Marker interface for criteria that can be used in WHERE/HAVING clauses */
	global interface Criteria {
		/**
		 * @description Returns the string representation of this criteria
		 * @return String representation for use in SOQL clauses
		 */
		String toString();
	}

	/** @description Interface for plugins that can process SOQL operations before/after execution */
	global interface PreAndPostProcessor {
		/**
		 * @description Processes SOQL requests before execution
		 * @param request The SOQL request being processed
		 */
		void processPreSoql(Soql.Request request);
		/**
		 * @description Processes SOQL requests after execution
		 * @param request The SOQL request that was processed
		 * @param results The results from the SOQL operation
		 */
		void processPostSoql(Soql.Request request, Object results);
		/**
		 * @description Processes SOQL errors
		 * @param request The SOQL request that failed
		 * @param error The exception that occurred
		 */
		void processSoqlError(Soql.Request request, Exception error);
	}

	/** @description Marker interface for objects that can be used in SELECT clauses */
	global interface Selectable {
		/**
		 * @description Returns the string representation of this selectable
		 * @return String representation for use in SELECT clauses
		 */
		String toString();
	}

	/** @description Mockable wrapper for Schema.AggregateResult that enables testing of aggregate queries */
	global virtual class AggregateResult {
		/** @description The result's values by field name or alias, which a mock subclass can set */
		protected Map<String, Object> params;

		/**
		 * @description Constructor that wraps a Schema.AggregateResult
		 * @param result The Schema.AggregateResult to wrap
		 */
		protected AggregateResult(Schema.AggregateResult result) {
			this.params = result?.getPopulatedFieldsAsMap() ?? new Map<String, Object>{};
		}

		/**
		 * @description Retrieves the value for the specified field or alias
		 * @param key The field name or alias to retrieve
		 * @return The value associated with the key
		 */
		global Object get(String key) {
			return this.params?.get(key);
		}
	}

	/** @description Represents an aggregate function in a SOQL query (COUNT, SUM, AVG, etc.) */
	global class Aggregation implements Soql.Selectable {
		/** @description The name to read the result by, or blank for SOQL's default, ex: `expr0` */
		private String alias;
		/** @description The aggregated field, or blank for a function that takes none, ex: `COUNT()` */
		private String innerFieldName;
		/** @description The function to apply, ex: `COUNT` */
		private Function function;

		/**
		 * @description Constructor for aggregation with function and field name
		 * @param function The aggregation function to apply
		 * @param innerFieldName The field name to aggregate
		 */
		global Aggregation(Soql.Function function, String innerFieldName) {
			this.alias = '';
			this.innerFieldName = innerFieldName;
			this.function = function;
		}

		/**
		 * @description Constructor for aggregation with function and SObjectField
		 * @param function The aggregation function to apply
		 * @param field The SObjectField to aggregate
		 */
		global Aggregation(Soql.Function function, SObjectField field) {
			this(function, field?.toString());
		}

		/**
		 * @description Constructor for aggregation with function and parent field
		 * @param function The aggregation function to apply
		 * @param field The parent field to aggregate
		 */
		global Aggregation(Soql.Function function, Soql.ParentField field) {
			this(function, field?.toString());
		}

		/**
		 * @description Constructor for aggregation with only function
		 * @param function The aggregation function to apply
		 */
		global Aggregation(Soql.Function function) {
			this(function, '');
		}

		/**
		 * @description Returns the aggregation as a formatted SOQL string
		 * @return The aggregation formatted for SOQL queries
		 */
		global override String toString() {
			List<String> components = new List<String>{ this.function?.toString(), this.innerFieldName, this.alias };
			String formatted = String.format('{0}({1}) {2}', components);
			return formatted?.trim();
		}

		/**
		 * @description Sets an alias for the aggregation result
		 * @param alias The alias to use for this aggregation
		 * @return This Aggregation instance for method chaining
		 */
		global Soql.Aggregation withAlias(String alias) {
			this.alias = alias;
			return this;
		}
	}

	/** @description Represents a bind variable for parameterized SOQL queries */
	global class Binder {
		/** @description The bind variable key */
		global String key { get; private set; }
		/** @description The bind variable value */
		global Object value { get; private set; }

		/**
		 * @description Constructor for bind variable with key and value
		 * @param key The bind variable key
		 * @param value The bind variable value
		 */
		global Binder(String key, Object value) {
			this.key = key;
			this.setValue(value);
		}

		/**
		 * @description Constructor for bind variable with key only
		 * @param key The bind variable key
		 */
		global Binder(String key) {
			this(key, null);
		}

		/**
		 * @description Retrieves the bind variable key
		 * @return The bind variable key
		 */
		global String getKey() {
			return this.key;
		}

		/**
		 * @description Retrieves the bind variable value
		 * @return The bind variable value
		 */
		global Object getValue() {
			return this.value;
		}

		/**
		 * @description Sets the bind variable value
		 * @param value The value to bind
		 * @return This Binder instance for method chaining
		 */
		global Soql.Binder setValue(Object value) {
			this.value = value;
			return this;
		}

		/**
		 * @description Returns the bind variable as a SOQL parameter string
		 * @return The bind variable formatted as ':key'
		 */
		global override String toString() {
			return ':' + this.getKey();
		}
	}

	/** @description Abstract base class providing fluent interface for building SOQL queries */
	global abstract class Builder {
		/** @description The configured access level for the query execution */
		global transient System.AccessLevel accessLevel { get; protected set; }
		/** @description Bind values by variable name, without the `:` prefix */
		global Map<String, Object> binds { get; protected set; }
		/** @description The queried object's name; a Subquery's FROM clause renders its relationship name instead */
		global String entity { get; protected set; }
		/** @description List of GROUP BY field names */
		global List<String> groupByClauses { get; protected set; }
		/** @description HAVING clause criteria for aggregate queries */
		global Soql.ConditionalLogic havingCriteria { get; protected set; }
		/** @description List of ORDER BY clauses */
		global List<String> orderByClauses { get; protected set; }
		/** @description Maximum number of rows to return (LIMIT clause) */
		global Integer rowLimit { get; protected set; }
		/** @description Number of rows to skip (OFFSET clause) */
		global Integer rowOffset { get; protected set; }
		/** @description Query scope (USING SCOPE clause) */
		global Soql.Scope scope { get; protected set; }
		/**
		 * @description The SELECT clauses; changes to the set change the query
		 * Reading it expands pending {@link selectAll} requests at the query's object and access level then
		 */
		global Set<String> selectClauses {
			get {
				this.resolveSelectAll();
				return this.selectables;
			}
			protected set {
				this.pendingSelectAll = null;
				this.selectables = value?.clone() ?? new Set<String>{};
			}
		}
		/** @description Query usage type (FOR UPDATE, FOR VIEW, etc.) */
		global Soql.Usage usage { get; protected set; }
		/** @description WHERE clause criteria for filtering records */
		global Soql.ConditionalLogic whereCriteria { get; protected set; }
		/** @description WITH clause for query hints */
		global String withClause { get; protected set; }
		/** @description Backing state for selectClauses, which callers can edit in place */
		private transient Set<String> selectables;
		/** @description The selectAll requests since selectClauses was last read, which expands them */
		private transient Soql.SelectAll pendingSelectAll;

		/** @description Constructor that initializes the builder with default values */
		protected Builder() {
			this.reset();
		}

		/**
		 * @description Converts the builder to a SOQL query string
		 * @return The complete SOQL query string
		 */
		global virtual override String toString() {
			String selectClause = this.getSelect();
			return this.buildQueryString(selectClause);
		}

		/**
		 * @description Adds multiple bind variables from a map
		 * @param valuesByKey Map of bind variable keys to values
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addBind(Map<String, Object> valuesByKey) {
			this.binds?.putAll(valuesByKey);
			return this;
		}

		/**
		 * @description Adds a single bind variable
		 * @param key The bind variable key
		 * @param value The bind variable value
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addBind(String key, Object value) {
			return this.addBind(new Map<String, Object>{ key => value });
		}

		/**
		 * @description Adds a bind variable using a Binder object
		 * @param binder The Binder object containing key and value
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addBind(Soql.Binder binder) {
			return this.addBind(binder?.getKey(), binder?.getValue());
		}

		/**
		 * @description Sets the access level for the query (USER_MODE or SYSTEM_MODE)
		 * @param accessLevel The access level to use
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setAccessLevel(System.AccessLevel accessLevel) {
			this.accessLevel = accessLevel;
			return this;
		}

		/**
		 * @description Resets the builder to its default state
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder reset() {
			this.accessLevel = System.AccessLevel.USER_MODE;
			this.binds = new Map<String, Object>{};
			this.groupByClauses = new List<String>{};
			this.havingCriteria = new Soql.ConditionalLogic();
			this.orderByClauses = new List<String>{};
			this.selectClauses = new Set<String>{ ID_REFERENCE };
			this.deselectRejectedId();
			this.whereCriteria = new Soql.ConditionalLogic();
			return this;
		}

		/**
		 * @description Casts this builder to an InnerQuery for use in subqueries
		 * @return This builder as an InnerQuery
		 */
		global Soql.InnerQuery toInnerQuery() {
			return (Soql.InnerQuery) this;
		}

		/**
		 * @description Casts this builder to a Soql instance for query execution
		 * @return This builder as a Soql instance
		 */
		global Soql toSoql() {
			return (Soql) this;
		}

		/**
		 * @description Casts this builder to a Subquery for use in SELECT clauses
		 * @return This builder as a Subquery
		 */
		global Soql.Subquery toSubquery() {
			return (Soql.Subquery) this;
		}

		/**
		 * @description Adds all fields of the object to the SELECT clause
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll() {
			this.getPendingSelectAll()?.addQueriedObject();
			return this;
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, 6 relationships away, SOQL's limit
		 * @param relationship1 First lookup
		 * @param relationship2 Second lookup
		 * @param relationship3 Third lookup
		 * @param relationship4 Fourth lookup
		 * @param relationship5 Fifth lookup
		 * @param relationship6 Sixth lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField relationship4,
			SObjectField relationship5,
			SObjectField relationship6
		) {
			Soql.ParentField lookupField = new Soql.ParentField(
				relationship1,
				relationship2,
				relationship3,
				relationship4,
				relationship5,
				relationship6
			);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, 5 relationships away
		 * @param relationship1 First lookup
		 * @param relationship2 Second lookup
		 * @param relationship3 Third lookup
		 * @param relationship4 Fourth lookup
		 * @param relationship5 Fifth lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField relationship4,
			SObjectField relationship5
		) {
			Soql.ParentField lookupField = new Soql.ParentField(
				relationship1,
				relationship2,
				relationship3,
				relationship4,
				relationship5
			);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, 4 relationships away
		 * @param relationship1 First lookup
		 * @param relationship2 Second lookup
		 * @param relationship3 Third lookup
		 * @param relationship4 Fourth lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField relationship4
		) {
			Soql.ParentField lookupField = new Soql.ParentField(
				relationship1,
				relationship2,
				relationship3,
				relationship4
			);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, 3 relationships away
		 * @param relationship1 First lookup
		 * @param relationship2 Second lookup
		 * @param relationship3 Third lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3
		) {
			Soql.ParentField lookupField = new Soql.ParentField(relationship1, relationship2, relationship3);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, 2 relationships away
		 * @param relationship1 First lookup
		 * @param relationship2 Second lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(SObjectField relationship1, SObjectField relationship2) {
			Soql.ParentField lookupField = new Soql.ParentField(relationship1, relationship2);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Adds all fields of a parent object to the SELECT clause, ex: Case.ContactId adds `Contact.Name`
		 * @param relationship1 The lookup
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder selectAll(SObjectField relationship1) {
			List<SObjectField> lookups = new List<SObjectField>{ relationship1 };
			Soql.ParentField lookupField = new Soql.ParentField(lookups);
			return this.selectAll(lookupField);
		}

		/**
		 * @description Selects all fields of a parent by its relationship path, ex: 'Contact.Account'
		 * @param relationshipPath Relationship names joined by dots, in any case
		 * @return This Builder instance for method chaining
		 * @throws System.IllegalArgumentException When the path is blank, or a relationship doesn't exist
		 */
		global Soql.Builder selectAll(String relationshipPath) {
			this.getPendingSelectAll()?.addPath(this.entity, relationshipPath);
			return this;
		}

		/**
		 * @description Selects all fields of the parent at the end of a lookup chain, ex: `Contact.Account.Name`
		 * A polymorphic lookup, ex: Case.OwnerId, takes the fields SOQL allows on it without TYPEOF
		 * @param lookupField The lookup, after any relationships to its object
		 * @return This Builder instance for method chaining
		 * @throws System.IllegalArgumentException When a field in the chain isn't a lookup
		 */
		global Soql.Builder selectAll(Soql.ParentField lookupField) {
			this.getPendingSelectAll()?.addParent(lookupField, null);
			return this;
		}

		/**
		 * @description Adds a field to the SELECT clause with an alias
		 * @param fieldName The field name to select
		 * @param alias The alias for the field
		 * @return This Builder instance for method chaining
		 * @throws System.IllegalArgumentException When the field name holds a subquery; use a {@link Soql.Subquery}
		 */
		global Soql.Builder addSelect(String fieldName, String alias) {
			this.validateSelectField(fieldName);
			String clause = String.join(new List<String>{ fieldName, alias }, ' ')?.trim();
			this.addSelectClause(clause);
			return this;
		}

		/**
		 * @description Adds an SObjectField to the SELECT clause with an alias
		 * @param field The SObjectField to select
		 * @param alias The alias for the field
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(SObjectField field, String alias) {
			return this.addSelect(field?.toString(), alias);
		}

		/**
		 * @description Adds a parent field to the SELECT clause with an alias
		 * @param field The parent field to select
		 * @param alias The alias for the field
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(Soql.ParentField field, String alias) {
			return this.addSelect(field?.toString(), alias);
		}

		/**
		 * @description Adds a field to the SELECT clause
		 * @param fieldName The field name to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(String fieldName) {
			return this.addSelect(fieldName, '');
		}

		/**
		 * @description Adds multiple SObjectFields to the SELECT clause
		 * @param fields List of SObjectFields to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(List<SObjectField> fields) {
			for (SObjectField field : fields) {
				this.addSelectField(field);
			}
			return this;
		}

		/**
		 * @description Adds 5 SObjectFields to the SELECT clause
		 * @param field1 First SObjectField to select
		 * @param field2 Second SObjectField to select
		 * @param field3 Third SObjectField to select
		 * @param field4 Fourth SObjectField to select
		 * @param field5 Fifth SObjectField to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(
			SObjectField field1,
			SObjectField field2,
			SObjectField field3,
			SObjectField field4,
			SObjectField field5
		) {
			return this.addSelect(new List<SObjectField>{ field1, field2, field3, field4, field5 });
		}

		/**
		 * @description Adds 4 SObjectFields to the SELECT clause
		 * @param field1 First SObjectField to select
		 * @param field2 Second SObjectField to select
		 * @param field3 Third SObjectField to select
		 * @param field4 Fourth SObjectField to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(
			SObjectField field1,
			SObjectField field2,
			SObjectField field3,
			SObjectField field4
		) {
			return this.addSelect(field1, field2, field3, field4, null);
		}

		/**
		 * @description Adds 3 SObjectFields to the SELECT clause
		 * @param field1 First SObjectField to select
		 * @param field2 Second SObjectField to select
		 * @param field3 Third SObjectField to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(SObjectField field1, SObjectField field2, SObjectField field3) {
			return this.addSelect(field1, field2, field3, null);
		}

		/**
		 * @description Adds 2 SObjectFields to the SELECT clause
		 * @param field1 First SObjectField to select
		 * @param field2 Second SObjectField to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(SObjectField field1, SObjectField field2) {
			return this.addSelect(field1, field2, null);
		}

		/**
		 * @description Adds a single SObjectField to the SELECT clause
		 * @param field The SObjectField to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(SObjectField field) {
			SObjectField nullField;
			return this.addSelect(field, nullField);
		}

		/**
		 * @description Adds multiple Selectable objects to the SELECT clause
		 * @param fields List of Selectable objects to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(List<Soql.Selectable> fields) {
			for (Soql.Selectable selectable : fields) {
				this.addSelectable(selectable);
			}
			return this;
		}

		/**
		 * @description Adds 5 Selectable objects to the SELECT clause
		 * @param field1 First Selectable object to select
		 * @param field2 Second Selectable object to select
		 * @param field3 Third Selectable object to select
		 * @param field4 Fourth Selectable object to select
		 * @param field5 Fifth Selectable object to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(
			Soql.Selectable field1,
			Soql.Selectable field2,
			Soql.Selectable field3,
			Soql.Selectable field4,
			Soql.Selectable field5
		) {
			return this.addSelect(new List<Soql.Selectable>{ field1, field2, field3, field4, field5 });
		}

		/**
		 * @description Adds 4 Selectable objects to the SELECT clause
		 * @param field1 First Selectable object to select
		 * @param field2 Second Selectable object to select
		 * @param field3 Third Selectable object to select
		 * @param field4 Fourth Selectable object to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(
			Soql.Selectable field1,
			Soql.Selectable field2,
			Soql.Selectable field3,
			Soql.Selectable field4
		) {
			return this.addSelect(field1, field2, field3, field4, null);
		}

		/**
		 * @description Adds 3 Selectable objects to the SELECT clause
		 * @param field1 First Selectable object to select
		 * @param field2 Second Selectable object to select
		 * @param field3 Third Selectable object to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(Soql.Selectable field1, Soql.Selectable field2, Soql.Selectable field3) {
			return this.addSelect(field1, field2, field3, null);
		}

		/**
		 * @description Adds 2 Selectable objects to the SELECT clause
		 * @param field1 First Selectable object to select
		 * @param field2 Second Selectable object to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(Soql.Selectable field1, Soql.Selectable field2) {
			return this.addSelect(field1, field2, null);
		}

		/**
		 * @description Adds a single Selectable object to the SELECT clause
		 * @param field The Selectable object to select
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addSelect(Soql.Selectable field) {
			return this.addSelect(field, null);
		}

		/**
		 * @description Removes all fields from the SELECT clause
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder deselectAll() {
			this.pendingSelectAll = null;
			this.selectables?.clear();
			return this;
		}

		/**
		 * @description Removes a field from the SELECT clause, including from pending {@link selectAll} requests
		 * A later selectAll request selects it again
		 * @param fieldName The field name to remove
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder deselect(String fieldName) {
			this.selectables?.remove(fieldName);
			this.pendingSelectAll?.exclude(fieldName);
			return this;
		}

		/**
		 * @description Removes a specific SObjectField from the SELECT clause
		 * @param field The SObjectField to remove
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder deselect(SObjectField field) {
			return this.deselect(field?.toString());
		}

		/**
		 * @description Removes a specific Selectable object from the SELECT clause
		 * @param selectable The Selectable object to remove
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder deselect(Soql.Selectable selectable) {
			return this.deselect(selectable?.toString());
		}

		/**
		 * @description Sets the FROM clause object type
		 * @param objectType The SObjectType to query from
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setFrom(SObjectType objectType) {
			String entityName = objectType?.toString();
			return this.setFrom(entityName);
		}

		/**
		 * @description Sets the FROM clause to the specified entity name string
		 * @param entityName The entity name to query from
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setFrom(String entityName) {
			this.entity = entityName;
			this.deselectRejectedId();
			return this;
		}

		/**
		 * @description Replaces the entire WHERE criteria tree
		 * @param criteria The ConditionalLogic criteria to use
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setWhereCriteria(Soql.ConditionalLogic criteria) {
			this.addBindsFromCriteria(criteria);
			this.whereCriteria = criteria;
			return this;
		}

		/**
		 * @description Replaces the entire HAVING criteria tree
		 * @param criteria The ConditionalLogic criteria to use
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setHavingCriteria(Soql.ConditionalLogic criteria) {
			this.addBindsFromCriteria(criteria);
			this.havingCriteria = criteria;
			return this;
		}

		/**
		 * @description Add a pre-formatted ORDER BY token verbatim (preserves round-trip fidelity)
		 * @param rawClause The raw ORDER BY clause to add
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addRawOrderBy(String rawClause) {
			this.orderByClauses?.add(rawClause);
			return this;
		}

		/**
		 * @description Set WITH clause to any value
		 * @param value The WITH clause value
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setWithClause(String value) {
			this.withClause = value;
			return this;
		}

		/**
		 * @description Sets the USING SCOPE clause
		 * @param scope The scope to use (MINE, EVERYTHING, etc.)
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setScope(Soql.Scope scope) {
			this.scope = scope;
			return this;
		}

		/**
		 * @description Adds a criteria object to the WHERE clause
		 * @param criteria The criteria to add
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addWhere(Soql.Criteria criteria) {
			this.addBindsFromCriteria(criteria);
			this.whereCriteria?.addCondition(criteria);
			return this;
		}

		/**
		 * @description Adds a WHERE condition using field name, operator, and value
		 * Copies the binds an InnerQuery or Binder value carries now, so finish an InnerQuery before adding it
		 * @param fieldName The field name to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addWhere(String fieldName, Soql.Operator operator, Object value) {
			Soql.Condition condition = new Soql.Condition(fieldName, operator, value);
			return this.addWhere(condition);
		}

		/**
		 * @description Adds a WHERE condition using SObjectField, operator, and value
		 * @param field The SObjectField to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addWhere(SObjectField field, Soql.Operator operator, Object value) {
			return this.addWhere(field?.toString(), operator, value);
		}

		/**
		 * @description Adds a WHERE condition using parent field, operator, and value
		 * @param field The parent field to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addWhere(Soql.ParentField field, Soql.Operator operator, Object value) {
			return this.addWhere(field?.toString(), operator, value);
		}

		/**
		 * @description Sets the logic type for combining WHERE conditions (AND/OR)
		 * @param newLogicType The logic type to use for WHERE conditions
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setOuterWhereLogic(Soql.LogicType newLogicType) {
			this.whereCriteria?.setLogicType(newLogicType);
			return this;
		}

		/**
		 * @description Deprecated, since API v68.0+ rejects WITH SECURITY_ENFORCED; it will be removed in v5.0.0
		 * Use `setAccessLevel(System.AccessLevel.USER_MODE)` instead, which this calls
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder withSecurityEnforced() {
			return this.setAccessLevel(System.AccessLevel.USER_MODE);
		}

		/**
		 * @description Adds a field to the GROUP BY clause
		 * @param fieldName The field name to group by
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addGroupBy(String fieldName) {
			// Note: GROUP BY queries should never assume an implicit "Id" in the query
			this.deselect(ID_REFERENCE);
			this.groupByClauses?.add(fieldName);
			return this;
		}

		/**
		 * @description Adds an SObjectField to the GROUP BY clause
		 * @param field The SObjectField to group by
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addGroupBy(SObjectField field) {
			return this.addGroupBy(field?.toString());
		}

		/**
		 * @description Adds a parent field to the GROUP BY clause
		 * @param field The parent field to group by
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addGroupBy(Soql.ParentField field) {
			return this.addGroupBy(field?.toString());
		}

		/**
		 * @description Adds a HAVING condition using aggregation, operator, and value
		 * @param aggregation The aggregation function to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addHaving(Soql.Aggregation aggregation, Soql.Operator operator, Object value) {
			String aggregate = aggregation?.toString();
			Soql.Condition condition = new Soql.Condition(aggregate, operator, value);
			this.addBindsFromValue(value);
			this.havingCriteria?.addCondition(condition);
			return this;
		}

		/**
		 * @description Sets the logic type for combining HAVING conditions (AND/OR)
		 * @param newLogicType The logic type to use for HAVING conditions
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setOuterHavingLogic(Soql.LogicType newLogicType) {
			this.havingCriteria?.setLogicType(newLogicType);
			return this;
		}

		/**
		 * @description Adds a sort order to the ORDER BY clause
		 * @param sortOrder The sort order specification
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addOrderBy(Soql.SortOrder sortOrder) {
			this.orderByClauses?.add(sortOrder?.toString());
			return this;
		}

		/**
		 * @description Adds an ORDER BY clause with field name and sort direction
		 * @param fieldName The field name to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addOrderBy(String fieldName, Soql.SortDirection direction) {
			Soql.SortOrder sortOrder = new Soql.SortOrder(fieldName, direction);
			return this.addOrderBy(sortOrder);
		}

		/**
		 * @description Adds an ORDER BY clause with SObjectField and sort direction
		 * @param field The SObjectField to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addOrderBy(SObjectField field, Soql.SortDirection direction) {
			return this.addOrderBy(field?.toString(), direction);
		}

		/**
		 * @description Adds an ORDER BY clause with parent field and sort direction
		 * @param field The parent field to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder addOrderBy(Soql.ParentField field, Soql.SortDirection direction) {
			return this.addOrderBy(field?.toString(), direction);
		}

		/**
		 * @description Sets the LIMIT clause for maximum number of rows to return
		 * @param rowLimit The maximum number of rows to return
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setRowLimit(Integer rowLimit) {
			this.rowLimit = rowLimit;
			return this;
		}

		/**
		 * @description Sets the OFFSET clause for number of rows to skip
		 * @param rowOffset The number of rows to skip
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setRowOffset(Integer rowOffset) {
			this.rowOffset = rowOffset;
			return this;
		}

		/**
		 * @description Sets the usage type for the query (FOR UPDATE, FOR VIEW, etc.)
		 * @param usage The usage type to apply
		 * @return This Builder instance for method chaining
		 */
		global Soql.Builder setUsage(Soql.Usage usage) {
			this.usage = usage;
			return this;
		}

		/**
		 * @description Copies a child query's binds, so the parent query runs with them
		 * @param childQuery The InnerQuery or Subquery
		 */
		protected void addBindsFromChildQuery(Soql.Builder childQuery) {
			Map<String, Object> childBinds = childQuery?.binds ?? new Map<String, Object>{};
			this.binds?.putAll(childBinds);
		}

		/**
		 * @description Shared by toString() and count queries, which supply their own SELECT clause
		 * @param selectClause The SELECT clause to use
		 * @return The complete SOQL query string
		 */
		protected String buildQueryString(String selectClause) {
			// Follows the SOQL syntax defined here:
			// https://developer.salesforce.com/docs/atlas.en-us.soql_sosl.meta/soql_sosl/sforce_api_calls_soql_select.htm#:~:text=SOQL%20query%20syntax%20consists%20of,typeOfField%20whenExpression%5B...%5D
			List<String> clauses = new List<String>{ selectClause, this.getFrom(), this.getOptionalArgs() };
			return String.format('SELECT {0} FROM {1} {2}', clauses)?.trim();
		}

		/**
		 * @description Renders a clause, ex: `WHERE Name = 'Acme'`, or null for a blank value, which leaves it out
		 * @param prefix The clause's keyword, ex: `WHERE`
		 * @param value The clause's value
		 * @return The clause, or null
		 */
		protected String constructClause(String prefix, Object value) {
			String renderedValue = value?.toString();
			return (String.isBlank(renderedValue) == false) ? (prefix + ' ' + renderedValue) : null;
		}

		/**
		 * @description Renders the FROM clause's object, which a Subquery replaces with its relationship name
		 * @return The FROM clause, without its keyword
		 */
		protected virtual String getFrom() {
			return this.entity?.toString();
		}

		/**
		 * @description Renders the GROUP BY clause
		 * @return The clause, or null when the query groups by no fields
		 */
		protected virtual String getGroupBy() {
			return (this.groupByClauses?.isEmpty() == false)
				? 'GROUP BY ' + String.join(this.groupByClauses, ', ')
				: null;
		}

		/**
		 * @description Builds the optional clauses of the SOQL query (WHERE, ORDER BY, etc.)
		 * @return String containing all optional query clauses
		 */
		protected String getOptionalArgs() {
			List<String> clauses = this.getOptionalClauses();
			List<String> renderedClauses = new List<String>{};
			for (String clause : clauses) {
				this.addRenderedClause(renderedClauses, clause);
			}
			return String.join(renderedClauses, ' ');
		}

		/**
		 * @description Builds the SELECT clause of the SOQL query
		 * @return String containing the SELECT clause fields
		 */
		protected virtual String getSelect() {
			List<String> clauses = new List<String>(this.selectClauses);
			return String.join(clauses, ', ');
		}

		/**
		 * @description Builds the usage clause (FOR UPDATE, FOR VIEW, etc.)
		 * @return String containing the usage clause
		 */
		protected virtual String getUsage() {
			return this.usage?.toString()?.replace('_', ' ');
		}

		/**
		 * @description Applies the rules some Selectables bring to the query that selects them
		 * @param selectable The Selectable being selected
		 */
		protected void handleSelectableLogic(Soql.Selectable selectable) {
			if (selectable instanceof Soql.Aggregation) {
				// Aggregate queries should never include the Id reference by itself
				this.deselect(ID_REFERENCE);
			} else if (selectable instanceof Soql.Subquery) {
				Soql.Subquery subquery = (Soql.Subquery) selectable;
				this.addBindsFromChildQuery(subquery);
			}
		}

		/** @description The access level's name for JSON output, since System.AccessLevel doesn't serialize */
		private String accessLevelName {
			// System.AccessLevel has no name(), and its toString() doesn't return its name
			get {
				return DatabaseLayer.Utils.AccessLevels.getName(this.accessLevel);
			}
		}

		/**
		 * @description Gets the {@link selectAll} requests since selectClauses was last read
		 * @return The pending requests
		 */
		private Soql.SelectAll getPendingSelectAll() {
			this.pendingSelectAll = this.pendingSelectAll ?? new Soql.SelectAll();
			return this.pendingSelectAll;
		}

		/** @description Adds the pending {@link selectAll} requests' fields, at the query's object and access level */
		private void resolveSelectAll() {
			Soql.SelectAll requests = this.pendingSelectAll;
			this.pendingSelectAll = null;
			List<String> clauses = requests?.expand(this.entity, this.accessLevel) ?? new List<String>{};
			this.selectables?.addAll(clauses);
		}

		/**
		 * @description Conditions nested in a ConditionalLogic skip addBindsFromValue, so this collects their binds
		 * @param criteria The WHERE or HAVING criteria
		 */
		private void addBindsFromCriteria(Soql.Criteria criteria) {
			if (criteria instanceof Soql.ConditionalLogic) {
				this.addBindsFromLogic((Soql.ConditionalLogic) criteria);
			} else if (criteria instanceof Soql.Condition) {
				this.addBindsFromCondition((Soql.Condition) criteria);
			}
		}

		/**
		 * @description Recurses so binds are found in ConditionalLogic nested to any depth
		 * @param logic The ConditionalLogic whose children are searched
		 */
		private void addBindsFromLogic(Soql.ConditionalLogic logic) {
			for (Soql.Criteria child : logic?.criterion) {
				this.addBindsFromCriteria(child);
			}
		}

		/**
		 * @description Only a Condition's value can carry a Binder or InnerQuery
		 * @param condition The Condition whose value is checked
		 */
		private void addBindsFromCondition(Soql.Condition condition) {
			Object value = condition?.value;
			this.addBindsFromValue(value);
		}

		/**
		 * @description Registers binds carried by an InnerQuery or Binder value, so callers don't need to call addBind
		 * @param value The WHERE or HAVING condition value
		 */
		private void addBindsFromValue(Object value) {
			if (value instanceof Soql.InnerQuery) {
				this.addBindsFromChildQuery((Soql.InnerQuery) value);
			} else if (value instanceof Soql.Binder) {
				this.addBindFromBinder((Soql.Binder) value);
			}
		}

		/**
		 * @description A key-only Binder is a placeholder, so it keeps any value the caller already set with addBind
		 * @param binder The Binder found in a WHERE or HAVING condition
		 */
		private void addBindFromBinder(Soql.Binder binder) {
			String key = binder?.getKey();
			Object value = binder?.getValue() ?? this.binds?.get(key);
			this.addBind(key, value);
		}

		/**
		 * @description Renders each optional clause in SOQL's order, with null for each the query leaves out
		 * @return The clauses
		 */
		private List<String> getOptionalClauses() {
			String orderBy = String.join(this.orderByClauses, ', ');
			return new List<String>{
				this.constructClause('USING SCOPE', this.scope),
				this.constructClause('WHERE', this.whereCriteria),
				this.constructClause('WITH', this.withClause),
				this.getGroupBy(),
				this.constructClause('HAVING', this.havingCriteria),
				this.constructClause('ORDER BY', orderBy),
				this.constructClause('LIMIT', this.rowLimit),
				this.constructClause('OFFSET', this.rowOffset),
				this.getUsage()
			};
		}

		/**
		 * @description Keeps a clause the query renders; a null clause is one the query leaves out
		 * @param renderedClauses The clauses kept so far
		 * @param clause The clause, or null
		 */
		private void addRenderedClause(List<String> renderedClauses, String clause) {
			if (clause != null) {
				renderedClauses?.add(clause);
			}
		}

		/**
		 * @description Adds a field to the SELECT clause; the shorter addSelect overloads pass null for unused slots
		 * @param field The field, or null to add nothing
		 */
		private void addSelectField(SObjectField field) {
			if (field != null) {
				this.addSelect(field?.toString());
			}
		}

		/**
		 * @description Adds a Selectable to the SELECT clause, with the rules it brings to the query
		 * @param selectable The Selectable, or null, which the shorter addSelect overloads pass for unused slots
		 */
		private void addSelectable(Soql.Selectable selectable) {
			if (selectable != null) {
				this.handleSelectableLogic(selectable);
				String clause = selectable?.toString();
				this.addSelectClause(clause);
			}
		}

		/**
		 * @description Adds a rendered clause to the SELECT clause
		 * @param clause The clause, ex: `Name` or `(SELECT Id FROM Contacts)`
		 */
		private void addSelectClause(String clause) {
			this.selectables?.add(clause);
			// A field added back after a deselect stays when pending selectAll requests expand
			this.pendingSelectAll?.include(clause);
		}

		/** @description Removes Id from SELECT when the queried object rejects it, ignoring case, as SOQL does */
		private void deselectRejectedId() {
			String objectName = this.entity?.toLowerCase();
			Boolean isRejected = ID_REJECTING_OBJECTS.contains(objectName);
			if (isRejected) {
				this.deselect(ID_REFERENCE);
			}
		}

		/**
		 * @description A subquery goes in as a Soql.Subquery, which carries its binds up; never as a String
		 * @param fieldName The field name to select
		 * @throws System.IllegalArgumentException When the field name holds a subquery, ex: `(SELECT Id FROM Contacts)`
		 */
		private void validateSelectField(String fieldName) {
			Boolean isSubquery = Soql.SUBQUERY?.matcher(fieldName ?? '')?.find() == true;
			if (isSubquery) {
				String message = 'Use a Soql.Subquery to select a subquery, not a String: ' + fieldName;
				System.IllegalArgumentException error = new System.IllegalArgumentException(message);
				throw error;
			}
		}
	}

	/** @description Represents a single condition in a WHERE or HAVING clause */
	global virtual class Condition implements Soql.Criteria {
		/** @description The field name or property being compared in this condition */
		global final String property { get; protected set; }
		/** @description The comparison operator used in this condition */
		global final Soql.Operator operator { get; protected set; }
		/** @description The value being compared against in this condition */
		global final Object value { get; protected set; }

		/**
		 * @description Constructor for condition with property name, operator, and value
		 * @param property The field name or property to compare
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 */
		global Condition(String property, Soql.Operator operator, Object value) {
			this.property = property;
			this.operator = operator;
			this.value = value;
			this.validateValue();
		}

		/**
		 * @description Constructor for condition with SObjectField, operator, and value
		 * @param field The SObjectField to compare
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 */
		global Condition(SObjectField field, Soql.Operator operator, Object value) {
			this(field?.toString(), operator, value);
		}

		/**
		 * @description Constructor for condition with parent field, operator, and value
		 * @param field The parent field to compare
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 */
		global Condition(Soql.ParentField field, Soql.Operator operator, Object value) {
			this(field?.toString(), operator, value);
		}

		/**
		 * @description Renders the condition, ex: `Name = 'Acme'`
		 * @return The condition, as it goes into SOQL
		 */
		global override String toString() {
			List<String> parts = new List<String>{
				this.property,
				this.operator?.toString(),
				this.formatValue(this.value)
			};
			return String.join(parts, ' ');
		}

		/**
		 * @description Renders a value in SOQL's syntax for its type
		 * @param value The value, or each value of a collection
		 * @return The value, as it goes into SOQL
		 */
		protected String formatValue(Object value) {
			if (value == null) {
				return 'null';
			} else if (value instanceof Date) {
				return this.processDate((Date) value);
			} else if (value instanceof DateTime) {
				return this.processDateTime((DateTime) value);
			} else if (value instanceof Iterable<Object>) {
				return this.processIterable((Iterable<Object>) value);
			} else if (value instanceof String) {
				return this.processString((String) value);
			} else {
				return String.valueOf(value);
			}
		}

		/**
		 * @description Renders each value of a collection, for IN and NOT IN
		 * @param values The values
		 * @return The values, ex: `('a', 'b')`
		 */
		protected String processIterable(Iterable<Object> values) {
			List<String> formattedValues = new List<String>{};
			for (Object value : values) {
				String formattedValue = this.formatValue(value);
				formattedValues?.add(formattedValue);
			}
			return '(' + String.join(formattedValues, ', ') + ')';
		}

		/**
		 * @description Renders a Date, ex: `2024-03-15`
		 * @param value The Date
		 * @return The Date, as it goes into SOQL
		 */
		private String processDate(Date value) {
			String soqlFormat = 'yyyy-MM-dd';
			// GMT midnight, since local midnight ahead of GMT formats as the previous day
			DateTime midnightGmt = DateTime.newInstanceGmt(value?.year(), value?.month(), value?.day());
			return midnightGmt?.formatGmt(soqlFormat);
		}

		/**
		 * @description Renders a DateTime in GMT, ex: `2024-03-15T00:00:00Z`
		 * @param value The DateTime
		 * @return The DateTime, as it goes into SOQL
		 */
		private String processDateTime(DateTime value) {
			String soqlFormat = 'yyyy-MM-dd\'T\'HH:mm:ss\'Z\'';
			return value?.formatGmt(soqlFormat);
		}

		/**
		 * @description Quotes a String value, unless `SoqlQuoteAllStrings` lets it go into SOQL as is
		 * @param value The string value
		 * @return The value as it goes into SOQL
		 */
		private String processString(String value) {
			Boolean isUnquoted = this.quotesAllStrings() ? this.isBindName(value) : this.isLegacyUnquoted(value);
			return isUnquoted ? value : this.operator?.processStringValue(value);
		}

		/**
		 * @description With `SoqlQuoteAllStrings` on, only a bare bind name, ex: `:name`, goes in unquoted
		 * @param value The string value
		 * @return True when the value is a bind name
		 */
		private Boolean isBindName(String value) {
			return Soql.BIND_NAME?.matcher(value)?.matches() == true;
		}

		/**
		 * @description With `SoqlQuoteAllStrings` off, binds, date literals, and DateTimes go in unquoted
		 * LIKE compares text, so it quotes date literals and DateTimes
		 * @param value The string value
		 * @return True when the value goes in unquoted
		 */
		private Boolean isLegacyUnquoted(String value) {
			Boolean isBind = value?.startsWith(':') == true;
			Boolean isLike = this.operator?.toString()?.endsWith('LIKE') == true;
			return isBind || (isLike == false && this.isUnquotedLiteral(value));
		}

		/**
		 * @description Only IN and NOT IN take a subquery, which goes in as a Soql.InnerQuery to carry its binds
		 * A String there that starts with `(` is a subquery or list written as text
		 * @throws System.IllegalArgumentException When an IN or NOT IN value is a String that starts with `(`
		 */
		private void validateValue() {
			String token = this.operator?.toString();
			Boolean isIn = token == 'IN' || token == 'NOT IN';
			Boolean isParenthesized =
				this.value instanceof String && ((String) this.value)?.trim()?.startsWith('(') == true;
			if (isIn && isParenthesized) {
				String message = 'Use a Soql.InnerQuery or a collection, not a String: ' + this.value;
				System.IllegalArgumentException error = new System.IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description Until the next major version, literal-like Strings go in unquoted unless the org opts in
		 * Typed values render the same either way
		 * @return True when the org opts in through the `SoqlQuoteAllStrings` parameter
		 */
		private Boolean quotesAllStrings() {
			return DatabaseLayer.Utils?.isParameterEnabled(Soql.QUOTE_ALL_STRINGS_PARAMETER) == true;
		}

		/**
		 * @description Date literals and DateTimes go into SOQL as is, without quotes
		 * @param value The string value
		 * @return True when the value is one of them
		 */
		private Boolean isUnquotedLiteral(String value) {
			Boolean isDateLiteral = DatabaseLayer.Utils.isDateLiteral(value);
			Boolean isDateTime = Soql.DATE_TIME?.matcher(value)?.matches() == true;
			return isDateLiteral || isDateTime;
		}
	}

	/** @description Manages complex conditional logic with AND/OR operations for WHERE and HAVING clauses */
	global class ConditionalLogic implements Soql.Criteria {
		/** @description List of criteria conditions for this conditional logic */
		private List<Soql.Criteria> criterion;
		/** @description The logic type for combining conditions (AND/OR) */
		private Soql.LogicType logicType;

		/** @description Starts with no criteria, joined with AND */
		global ConditionalLogic() {
			this.criterion = new List<Soql.Criteria>{};
			this.logicType = Soql.LogicType.ALL_CONDITIONS;
		}

		/**
		 * @description Adds multiple criteria conditions to this conditional logic
		 * @param criterion List of criteria to add
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic addCondition(List<Soql.Criteria> criterion) {
			this.criterion?.addAll(criterion);
			return this;
		}

		/**
		 * @description Adds a single criteria condition to this conditional logic
		 * @param criteria The criteria to add
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic addCondition(Soql.Criteria criteria) {
			return this.addCondition(new List<Soql.Criteria>{ criteria });
		}

		/**
		 * @description Adds a condition using field name, operator, and value
		 * @param fieldName The field name to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic addCondition(String fieldName, Soql.Operator operator, Object value) {
			Soql.Condition condition = new Soql.Condition(fieldName, operator, value);
			return this.addCondition(condition);
		}

		/**
		 * @description Adds a condition using SObjectField, operator, and value
		 * @param field The SObjectField to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic addCondition(SObjectField field, Soql.Operator operator, Object value) {
			return this.addCondition(field?.toString(), operator, value);
		}

		/**
		 * @description Adds a condition using parent field, operator, and value
		 * @param field The parent field to filter on
		 * @param operator The comparison operator
		 * @param value The value to compare against
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic addCondition(Soql.ParentField field, Soql.Operator operator, Object value) {
			return this.addCondition(field?.toString(), operator, value);
		}

		/**
		 * @description Sets the logic type for combining conditions (AND/OR)
		 * @param logicType The logic type to use
		 * @return This ConditionalLogic instance for method chaining
		 */
		global ConditionalLogic setLogicType(Soql.LogicType logicType) {
			this.logicType = logicType;
			return this;
		}

		/**
		 * @description Joins the criteria, with nested logic in parentheses, so SOQL applies its operator first
		 * @return The criteria, as they go into SOQL
		 */
		global override String toString() {
			String delimiter = ' ' + this.getPredicate() + ' ';
			List<String> renderedCriteria = new List<String>{};
			for (Soql.Criteria criteria : this.criterion) {
				String rendered = this.renderCriteria(criteria);
				renderedCriteria?.add(rendered);
			}
			return String.join(renderedCriteria, delimiter)?.trim();
		}

		/**
		 * @description Gets the predicate string (AND/OR) based on the logic type
		 * @return The predicate string for combining conditions
		 */
		private String getPredicate() {
			return (this.logicType == Soql.LogicType.ANY_CONDITIONS) ? 'OR' : 'AND';
		}

		/**
		 * @description Wraps nested logic in parentheses, so SOQL applies its operator before this one's
		 * @param criteria A condition, or nested logic
		 * @return The criteria, as it goes into SOQL
		 */
		private String renderCriteria(Soql.Criteria criteria) {
			String rendered = criteria?.toString();
			return (criteria instanceof Soql.ConditionalLogic) ? '(' + rendered + ')' : rendered;
		}
	}

	/** @description Operator for LIKE queries with wildcard patterns for contains operations */
	global virtual class ContainsOperator extends Soql.Operator {
		/**
		 * @description Constructor for ContainsOperator
		 * @param token The operator token
		 */
		private ContainsOperator(String token) {
			super(token);
		}

		/**
		 * @description Processes string values for CONTAINS operator by adding wildcard characters
		 * @param value The string value to process
		 * @return The processed string value with wildcards
		 */
		public override String processStringValue(String value) {
			return '\'%' + this.escapeLikeValue(value) + '%\'';
		}
	}

	/** @description Mockable wrapper for Database.Cursor that enables testing of cursor-based queries */
	global virtual class Cursor {
		/** @description The wrapped cursor, or null in a mock subclass */
		protected Database.Cursor cursor;
		/** @description The cursor's record count, which a mock subclass can compute instead */
		protected Integer numRecords {
			get {
				return this.cursor?.getNumRecords();
			}
		}

		/**
		 * @description Protected, so only a query or a mock subclass builds one
		 * @param cursor The cursor to wrap
		 */
		protected Cursor(Database.Cursor cursor) {
			this.cursor = cursor;
		}

		/**
		 * @description Fetches records from the cursor starting at the specified position
		 * @param position The starting position to fetch from
		 * @param count The number of records to fetch
		 * @return List of SObject records fetched from the cursor
		 * @throws DatabaseLayer.LimitException When the fetch would exceed the transaction's fetch call or query limit
		 */
		global virtual List<SObject> fetch(Integer position, Integer count) {
			try {
				this.checkFetchLimits(count);
				return this.cursor?.fetch(position, count);
			} catch (System.InvalidParameterValueException error) {
				// Apex can't construct this exception, so real and mock cursors both throw a wrapper instead
				String message = error?.getMessage();
				Soql.InvalidParameterValueException wrapper = new Soql.InvalidParameterValueException(message);
				throw wrapper;
			}
		}

		/**
		 * @description Checks that a fetch, the query it spends, and its rows fit the budget; mock cursors call it too
		 * @param count The number of rows the fetch spends
		 * @throws DatabaseLayer.LimitException When the fetch would exceed a fetch call, query, or row limit
		 */
		protected void checkFetchLimits(Integer count) {
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getFetchCosts(count);
			DatabaseLayer.Limits?.check(costs);
		}

		/**
		 * @description How much of each limit a fetch spends; mock cursors record it
		 * @param count The number of rows the fetch spends
		 * @return A query, a fetch call, and a row per fetched record
		 */
		protected Map<DatabaseLayerLimits.GovernorLimit, Integer> getFetchCosts(Integer count) {
			return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{
				DatabaseLayer.Limits.QUERIES => 1,
				DatabaseLayer.Limits.FETCH_CALLS_ON_APEX_CURSOR => 1,
				DatabaseLayer.Limits.QUERY_ROWS => count ?? 0
			};
		}

		/**
		 * @description Gets the underlying Database.Cursor instance
		 * @return The wrapped Database.Cursor instance
		 */
		global Database.Cursor getCursor() {
			return this.cursor;
		}

		/**
		 * @description Gets the total number of records available in the cursor
		 * @return The total number of records in the cursor
		 */
		global virtual Integer getNumRecords() {
			return this.numRecords;
		}
	}

	/** @description Operator for LIKE queries with wildcard patterns for ends-with operations */
	global class EndsWithOperator extends Soql.Operator {
		/**
		 * @description Constructor for EndsWithOperator
		 * @param token The operator token
		 */
		private EndsWithOperator(String token) {
			super(token);
		}

		/**
		 * @description Processes string values for ENDS_WITH operator by adding prefix wildcard
		 * @param value The string value to process
		 * @return The processed string value with prefix wildcard
		 */
		public override String processStringValue(String value) {
			return '\'%' + this.escapeLikeValue(value) + '\'';
		}
	}

	/** @description Represents a subquery for use in WHERE clauses and other contexts requiring inner queries */
	global virtual class InnerQuery extends Soql.Builder implements Soql.Selectable {
		/** @description Default constructor that removes the default Id field from SELECT */
		protected InnerQuery() {
			this.deselect(ID_REFERENCE);
		}

		/**
		 * @description Constructor that sets the FROM clause to the specified object type
		 * @param objectType The SObjectType to query from
		 */
		global InnerQuery(SObjectType objectType) {
			this();
			this.setFrom(objectType);
		}

		/**
		 * @description Constructor that sets the FROM clause to the specified entity name string
		 * @param entityName The entity name to query from
		 */
		global InnerQuery(String entityName) {
			this();
			this.setFrom(entityName);
		}

		/**
		 * @description Renders the query in parentheses, as SOQL nests it
		 * @return The query, ex: `(SELECT AccountId FROM Contact)`
		 */
		global override String toString() {
			return '(' + super.toString() + ')';
		}
	}

	/**
	 * @description Thrown for an invalid {@link Soql.RelativeDateLiteral}
	 * Also wraps the System.InvalidParameterValueException an invalid Database.Cursor fetch throws
	 */
	global class InvalidParameterValueException extends Exception {
	}

	/** @description Base class for SOQL operators (=, !=, LIKE, IN, etc.) with string value processing */
	global virtual class Operator {
		/** @description The operator as SOQL writes it, ex: `NOT IN` */
		private String token;

		/**
		 * @description Constructor for operator with specified token
		 * @param token The SOQL operator token (=, !=, LIKE, etc.)
		 */
		protected Operator(String token) {
			this.token = token;
		}

		/**
		 * @description Processes a string value for use in SOQL queries by adding quotes and escaping
		 * @param value The string value to process
		 * @return The processed string value with proper escaping and quotes
		 */
		public virtual String processStringValue(String value) {
			return '\'' + this.escapeValue(value) + '\'';
		}

		/**
		 * @description Escapes a value for a LIKE pattern, so its `%` and `_` match only themselves, not any characters
		 * @param value The string value to escape
		 * @return The value with its quotes, backslashes, control characters, and wildcards escaped
		 */
		protected String escapeLikeValue(String value) {
			return this.escapeValue(value)?.replace('%', '\\%')?.replace('_', '\\_');
		}

		/**
		 * @description Renders the operator
		 * @return The operator as SOQL writes it, ex: `NOT IN`
		 */
		global override String toString() {
			return this.token;
		}

		/**
		 * @description Escapes a value for a string literal
		 * Control characters become SOQL escapes, ex: `\n`, so the query doesn't break across lines
		 * @param value The string value to escape
		 * @return The value with its quotes, backslashes, and control characters escaped
		 */
		private String escapeValue(String value) {
			return String.escapeSingleQuotes(value)
				?.replace('\b', '\\b')
				?.replace('\f', '\\f')
				?.replace('\n', '\\n')
				?.replace('\r', '\\r')
				?.replace('\t', '\\t');
		}
	}

	/**
	 * @description A field on a parent object, through its lookups, ex: `Account.Owner.Name`
	 * SOQL reaches at most 5 relationships away from the queried object
	 */
	global class ParentField implements Soql.Selectable {
		/** @description Read by Soql.SelectAll, which expands the parent at the end of a chain of lookups */
		private transient List<SObjectField> fieldChain;
		/** @description The field as SOQL references it, ex: `Account.Owner.Name` */
		private String fieldReference;
		/** @description The chain as relationships, its last field included, ex: `Owner.Profile` */
		private String relationshipReference;

		/**
		 * @description Constructor that creates a parent field reference from a chain of relationship fields
		 * @param relationshipFieldChain List of SObjectFields representing the relationship chain
		 */
		global ParentField(List<SObjectField> relationshipFieldChain) {
			// A copy, so a caller that reuses its list can't change this field's lookups
			List<SObjectField> fields = relationshipFieldChain ?? new List<SObjectField>{};
			this.fieldChain = new List<SObjectField>(fields);
			this.computeReferences(this.fieldChain);
		}

		/**
		 * @description Constructor for 5 relationship levels deep
		 * @param relationship1 First relationship field
		 * @param relationship2 Second relationship field
		 * @param relationship3 Third relationship field
		 * @param relationship4 Fourth relationship field
		 * @param relationship5 Fifth relationship field
		 * @param field The target field
		 */
		global ParentField(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField relationship4,
			SObjectField relationship5,
			SObjectField field
		) {
			this(
				new List<SObjectField>{
					relationship1,
					relationship2,
					relationship3,
					relationship4,
					relationship5,
					field
				}
			);
		}

		/**
		 * @description Constructor for 4 relationship levels deep
		 * @param relationship1 First relationship field
		 * @param relationship2 Second relationship field
		 * @param relationship3 Third relationship field
		 * @param relationship4 Fourth relationship field
		 * @param field The target field
		 */
		global ParentField(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField relationship4,
			SObjectField field
		) {
			this(new List<SObjectField>{ relationship1, relationship2, relationship3, relationship4, field });
		}

		/**
		 * @description Constructor for 3 relationship levels deep
		 * @param relationship1 First relationship field
		 * @param relationship2 Second relationship field
		 * @param relationship3 Third relationship field
		 * @param field The target field
		 */
		global ParentField(
			SObjectField relationship1,
			SObjectField relationship2,
			SObjectField relationship3,
			SObjectField field
		) {
			this(new List<SObjectField>{ relationship1, relationship2, relationship3, field });
		}

		/**
		 * @description Constructor for 2 relationship levels deep
		 * @param relationship1 First relationship field
		 * @param relationship2 Second relationship field
		 * @param field The target field
		 */
		global ParentField(SObjectField relationship1, SObjectField relationship2, SObjectField field) {
			this(new List<SObjectField>{ relationship1, relationship2, field });
		}

		/**
		 * @description Constructor for 1 relationship level deep
		 * @param relationship1 The relationship field
		 * @param field The target field
		 */
		global ParentField(SObjectField relationship1, SObjectField field) {
			this(new List<SObjectField>{ relationship1, field });
		}

		/**
		 * @description Outputs the SOQL relationship of the compound field
		 * @return The dot-notation relationship reference string
		 */
		global String getRelationshipName() {
			return this.relationshipReference;
		}

		/**
		 * @description Renders the field as SOQL references it
		 * @return The field, ex: `Account.Owner.Name`
		 */
		global override String toString() {
			return this.fieldReference;
		}

		/**
		 * @description Computes dot-notation string representations from the field chain
		 * @param fields List of fields in the relationship chain
		 */
		private void computeReferences(List<SObjectField> fields) {
			List<String> relationshipNames = this.getRelationshipNames(fields);
			this.relationshipReference = String.join(relationshipNames, '.');
			this.fieldReference = this.buildFieldReference(fields, relationshipNames);
		}

		/**
		 * @description Ends the reference in the target field itself, not its relationship, ex: `Account.OwnerId`
		 * @param fields The fields in the relationship chain
		 * @param relationshipNames Each field's relationship name, in order; its last one is replaced
		 * @return The field as SOQL references it
		 */
		private String buildFieldReference(List<SObjectField> fields, List<String> relationshipNames) {
			Integer lastIndex = fields?.size() - 1;
			SObjectField targetField = fields?.get(lastIndex);
			String targetFieldApiName = targetField?.toString();
			relationshipNames?.set(lastIndex, targetFieldApiName);
			return String.join(relationshipNames, '.');
		}

		/**
		 * @description Gets each field's relationship name, or null for a field that isn't a lookup
		 * @param fields The fields in the relationship chain
		 * @return The relationship names, in order
		 */
		private List<String> getRelationshipNames(List<SObjectField> fields) {
			List<String> relationshipNames = new List<String>{};
			for (SObjectField field : fields) {
				String relationshipName = field?.getDescribe()?.getRelationshipName();
				relationshipNames?.add(relationshipName);
			}
			return relationshipNames;
		}
	}

	/** @description Mockable wrapper for Database.QueryLocator that enables testing of batch processing queries */
	global virtual class QueryLocator {
		/** @description The wrapped locator, or null in a mock subclass */
		protected transient Database.QueryLocator locator;

		/**
		 * @description Protected, so only a query or a mock subclass builds one
		 * @param locator The locator to wrap
		 */
		protected QueryLocator(Database.QueryLocator locator) {
			this.locator = locator;
		}

		/**
		 * @description Gets the underlying Database.QueryLocator instance
		 * @return The wrapped Database.QueryLocator instance
		 */
		global virtual Database.QueryLocator getLocator() {
			return this.locator;
		}

		/**
		 * @description Gets the SOQL query string from the query locator
		 * @return The SOQL query string
		 */
		global virtual String getQuery() {
			return this.locator?.getQuery();
		}

		/**
		 * @description Gets an iterator for processing records in the query locator
		 * @return Iterator for processing SObject records
		 */
		global virtual System.Iterator<SObject> iterator() {
			return (System.Iterator<SObject>) this.locator?.iterator();
		}
	}

	/**
	 * @description Builds the SOQL date literals that take a number
	 * Reach it through {@link Soql.RelativeDate}
	 */
	global class RelativeDateFactory {
		/**
		 * @description The one unit that's `count` units before the current one, ex: `N_DAYS_AGO:2`
		 * @param count The number of units back
		 * @param unit The unit
		 * @return The date literal
		 * @throws Soql.InvalidParameterValueException When the number is null or negative, or the unit is null
		 */
		global Soql.RelativeDateLiteral ago(Integer count, Soql.DateUnit unit) {
			return new Soql.RelativeDateLiteral('N_{0}_AGO', count, unit);
		}

		/**
		 * @description The last `count` units, ex: `LAST_N_DAYS:30`
		 * @param count The number of units
		 * @param unit The unit
		 * @return The date literal
		 * @throws Soql.InvalidParameterValueException When the number is null or negative, or the unit is null
		 */
		global Soql.RelativeDateLiteral last(Integer count, Soql.DateUnit unit) {
			return new Soql.RelativeDateLiteral('LAST_N_{0}', count, unit);
		}

		/**
		 * @description The next `count` units, ex: `NEXT_N_QUARTERS:2`
		 * @param count The number of units
		 * @param unit The unit
		 * @return The date literal
		 * @throws Soql.InvalidParameterValueException When the number is null or negative, or the unit is null
		 */
		global Soql.RelativeDateLiteral next(Integer count, Soql.DateUnit unit) {
			return new Soql.RelativeDateLiteral('NEXT_N_{0}', count, unit);
		}
	}

	/**
	 * @description A date literal that takes a number, ex: `LAST_N_DAYS:30`; build one with {@link Soql.RelativeDate}
	 * For a literal that takes no number, ex: `TODAY`, use {@link Soql.DateLiteral}
	 */
	global class RelativeDateLiteral {
		/** @description The rendered date literal, ex: `LAST_N_DAYS:30` */
		private final String literal;

		/**
		 * @description Private, so callers build one with {@link Soql.RelativeDate}
		 * @param template The literal's name, with `{0}` in place of the unit, ex: `LAST_N_{0}`
		 * @param count The number of units
		 * @param unit The unit
		 * @throws Soql.InvalidParameterValueException When the number is null or negative, or the unit is null
		 */
		private RelativeDateLiteral(String template, Integer count, Soql.DateUnit unit) {
			this.literal = this.render(template, count, unit);
			this.validate();
		}

		/**
		 * @description Renders the date literal, ex: `LAST_N_DAYS:30`
		 * @return The date literal
		 */
		global override String toString() {
			return this.literal;
		}

		/**
		 * @description Fills the unit into the literal's name, then appends the number
		 * @param template The literal's name, with `{0}` in place of the unit, ex: `LAST_N_{0}`
		 * @param count The number of units
		 * @param unit The unit
		 * @return The date literal, ex: `LAST_N_DAYS:30`
		 */
		private String render(String template, Integer count, Soql.DateUnit unit) {
			String unitName = unit?.name() ?? '';
			String literalName = template?.replace('{0}', unitName);
			return literalName + ':' + count;
		}

		/**
		 * @description Rejects what SOQL's date literal grammar does: a null unit, or a null or negative number
		 * @throws Soql.InvalidParameterValueException When the literal isn't a valid SOQL date literal
		 */
		private void validate() {
			if (DatabaseLayer.Utils.isDateLiteral(this.literal) == false) {
				String message = 'Invalid relative date: ' + this.literal;
				Soql.InvalidParameterValueException error = new Soql.InvalidParameterValueException(message);
				throw error;
			}
		}
	}

	/** @description Encapsulates a single SOQL operation with all its parameters and execution logic */
	global inherited sharing virtual class Request {
		/** @description Indicates whether this request is using mock SOQL behavior */
		global Boolean isMockSoql { get; protected set; }
		/** @description The type of SOQL operation being performed */
		global Soql.Operation operation { get; private set; }
		/** @description The Soql query instance being executed */
		global Soql query { get; private set; }
		/** @description The SOQL query string representation */
		global String queryString {
			get {
				return (this.operation == Soql.Operation.COUNT_QUERY)
					? this.query?.toCountQueryString()
					: this.query?.toString();
			}
		}
		/** @description The query's access level, read when the request was built */
		protected transient System.AccessLevel accessLevel { get; private set; }
		/** @description The query's binds, read when the request was built */
		protected transient Map<String, Object> binds { get; private set; }

		/**
		 * @description Protected, so only a query or a mock subclass builds one
		 * @param query The query to run
		 * @param operation How to run it
		 */
		protected Request(Soql query, Soql.Operation operation) {
			this.accessLevel = query?.accessLevel;
			this.binds = query?.binds;
			this.isMockSoql = false;
			this.operation = operation;
			this.query = query;
		}

		/**
		 * @description Processes the SOQL request with pre/post processing and error handling
		 * @return The result of the SOQL operation
		 */
		public Object process() {
			try {
				DatabaseLayer.Plugins.Soql?.processPreSoql(this);
				this.checkLimits();
				Object results = this.performQueryOperation();
				DatabaseLayer.Plugins.Soql?.processPostSoql(this, results);
				return results;
			} catch (Exception error) {
				DatabaseLayer.Plugins.Soql?.processSoqlError(this, error);
				String augmentedMessage = error?.getMessage() + '\nQuery: [' + this.queryString + ']';
				error?.setMessage(augmentedMessage);
				throw error;
			}
		}

		/**
		 * @description Performs the appropriate query operation based on the operation type
		 * @return The result of the query operation
		 */
		protected Object performQueryOperation() {
			Object results;
			switch on this.operation {
				when AGGREGATE_QUERY {
					results = this.doAggregateQuery();
				}
				when COUNT_QUERY {
					results = this.doCountQuery();
				}
				when GET_CURSOR {
					results = this.doGetCursor();
				}
				when GET_QUERY_LOCATOR {
					results = this.doGetQueryLocator();
				}
				when else {
					results = this.doQuery();
				}
			}
			return results;
		}

		/**
		 * @description Executes an aggregate query and wraps results in AggregateResult objects
		 * @return List of wrapped aggregate results
		 */
		protected virtual List<Soql.AggregateResult> doAggregateQuery() {
			List<Schema.AggregateResult> results = (List<Schema.AggregateResult>) this.doQuery();
			return this.wrapAggregateResults(results);
		}

		/**
		 * @description Executes a COUNT query and returns the number of matching records
		 * @return Integer count of matching records
		 */
		protected virtual Integer doCountQuery() {
			return Database.countQueryWithBinds(this.queryString, this.binds, this.accessLevel);
		}

		/**
		 * @description Executes the query and returns a cursor for result processing
		 * @return Soql.Cursor wrapper for the query results
		 */
		protected virtual Soql.Cursor doGetCursor() {
			Database.Cursor cursor = Database.getCursorWithBinds(this.queryString, this.binds, this.accessLevel);
			return new Soql.Cursor(cursor);
		}

		/**
		 * @description Executes the query and returns a query locator for batch processing
		 * @return Soql.QueryLocator wrapper for batch processing
		 */
		protected virtual Soql.QueryLocator doGetQueryLocator() {
			Database.QueryLocator locator = Database.getQueryLocatorWithBinds(
				this.queryString,
				this.binds,
				this.accessLevel
			);
			return new Soql.QueryLocator(locator);
		}

		/**
		 * @description Executes the basic SOQL query and returns matching records
		 * @return List of SObject records matching the query criteria
		 */
		protected virtual Object doQuery() {
			return Database.queryWithBinds(this.queryString, this.binds, this.accessLevel);
		}

		/**
		 * @description Checks that the query and its subqueries fit the budget
		 * Virtual so MockSoql can record the costs, which the platform records for real queries
		 * @throws DatabaseLayer.LimitException When the query would exceed a limit
		 */
		protected virtual void checkLimits() {
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getLimitCosts();
			DatabaseLayer.Limits?.check(costs);
		}

		/**
		 * @description How much of each limit the query spends
		 * Opening a cursor spends no query, since each {@link Soql.Cursor.fetch} checks its own
		 * Custom metadata queries spend none without long text fields, as {@link Cmdt} reads them
		 * @return A query plus an aggregate query per subquery, or nothing for a cursor or custom metadata
		 */
		protected Map<DatabaseLayerLimits.GovernorLimit, Integer> getLimitCosts() {
			Boolean isCustomMetadata = this.query?.entity?.endsWithIgnoreCase('__mdt') == true;
			if (this.operation != Soql.Operation.GET_CURSOR && isCustomMetadata == false) {
				Integer numSubqueries = this.countSubqueries();
				return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{
					DatabaseLayer.Limits.QUERIES => 1,
					DatabaseLayer.Limits.AGGREGATE_QUERIES => numSubqueries
				};
			} else {
				return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{};
			}
		}

		/**
		 * @description Counts SELECT subqueries, nested ones included, since each spends an aggregate query
		 * Semi-joins in their WHERE clauses spend none, and a COUNT() query drops them all
		 * @return The number of subqueries the query runs
		 */
		private Integer countSubqueries() {
			String selectClause = (this.operation == Soql.Operation.COUNT_QUERY) ? '' : this.query?.getSelect();
			Integer numSelects = this.countMatches(Soql.SUBQUERY, selectClause);
			Integer numSemiJoins = this.countMatches(Soql.SEMI_JOIN, selectClause);
			return numSelects - numSemiJoins;
		}

		/**
		 * @description Counts the pattern's matches in the text
		 * @param regex The pattern to find
		 * @param text The text to search
		 * @return The number of matches
		 */
		private Integer countMatches(Pattern regex, String text) {
			Matcher matcher = regex?.matcher(text ?? '');
			Integer numMatches = 0;
			while (matcher?.find() == true) {
				numMatches++;
			}
			return numMatches;
		}

		/**
		 * @description Wraps each result, so tests can mock aggregate results
		 * @param results The query's results
		 * @return The wrapped results, in order
		 */
		private List<Soql.AggregateResult> wrapAggregateResults(List<Schema.AggregateResult> results) {
			List<Soql.AggregateResult> wrappers = new List<Soql.AggregateResult>{};
			for (Schema.AggregateResult result : results) {
				Soql.AggregateResult wrapper = new Soql.AggregateResult(result);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Represents an ORDER BY clause specification with field names, sort direction, and null ordering */
	global class SortOrder {
		/** @description The fields to sort by, in order */
		private List<String> fieldNames;
		/** @description Applies to every field, since SOQL takes a direction per field */
		private Soql.SortDirection direction;
		/** @description Applies to every field, since SOQL takes a null order per field */
		private Soql.NullOrder nullOrder;

		/**
		 * @description Constructor for sort order with multiple field names
		 * @param fieldNames List of field names to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(List<String> fieldNames, Soql.SortDirection direction) {
			this.fieldNames = fieldNames;
			this.direction = direction;
			this.nullOrder = Soql.NullOrder.NULLS_LAST;
		}

		/**
		 * @description Constructor for sort order with a single field name
		 * @param fieldName The field name to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(String fieldName, Soql.SortDirection direction) {
			this(new List<String>{ fieldName }, direction);
		}

		/**
		 * @description Constructor for sort order with multiple SObjectFields
		 * @param fields List of SObjectFields to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(List<SObjectField> fields, Soql.SortDirection direction) {
			this(new List<String>{}, direction);
			this.addFieldNames(fields);
		}

		/**
		 * @description Constructor for sort order with a single SObjectField
		 * @param field The SObjectField to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(SObjectField field, Soql.SortDirection direction) {
			this(new List<SObjectField>{ field }, direction);
		}

		/**
		 * @description Constructor for sort order with multiple parent fields
		 * @param fields List of parent fields to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(List<Soql.ParentField> fields, Soql.SortDirection direction) {
			this(new List<String>{}, direction);
			this.addFieldNames(fields);
		}

		/**
		 * @description Constructor for sort order with a single parent field
		 * @param field The parent field to sort by
		 * @param direction The sort direction (ASCENDING or DESCENDING)
		 */
		global SortOrder(Soql.ParentField field, Soql.SortDirection direction) {
			this(new List<Soql.ParentField>{ field }, direction);
		}

		/**
		 * @description Sets the null ordering for the sort order
		 * @param nullOrder The null ordering (NULLS_FIRST or NULLS_LAST)
		 * @return This SortOrder instance for method chaining
		 */
		global SortOrder setNullOrder(Soql.NullOrder nullOrder) {
			this.nullOrder = nullOrder;
			return this;
		}

		/**
		 * @description Renders each field with the direction and null order, since SOQL applies them per field
		 * @return The ORDER BY items, ex: `Amount DESC NULLS LAST, CloseDate DESC NULLS LAST`
		 */
		global override String toString() {
			String ordering = this.getDirection() + ' ' + this.getNullOrder();
			List<String> items = new List<String>{};
			for (String fieldName : this.fieldNames) {
				items?.add(fieldName + ' ' + ordering);
			}
			return String.join(items, ', ');
		}

		/**
		 * @description Renders the direction as SOQL abbreviates it
		 * @return `ASC` or `DESC`
		 */
		private String getDirection() {
			return this.direction?.name()?.replace('ENDING', '');
		}

		/**
		 * @description Renders the null order as SOQL writes it
		 * @return `NULLS FIRST` or `NULLS LAST`
		 */
		private String getNullOrder() {
			return this.nullOrder?.name()?.replace('_', ' ');
		}

		/**
		 * @description Adds each field's name to the fields to sort by, including null for a null field
		 * @param fields SObjectFields or parent fields to sort by
		 */
		private void addFieldNames(List<Object> fields) {
			for (Object field : fields) {
				String fieldName = String.valueOf(field);
				this.fieldNames?.add(fieldName);
			}
		}
	}

	/** @description Operator for LIKE queries with wildcard patterns for starts-with operations */
	global class StartsWithOperator extends Soql.Operator {
		/**
		 * @description Constructor for StartsWithOperator
		 * @param token The operator token
		 */
		private StartsWithOperator(String token) {
			super(token);
		}

		/**
		 * @description Processes string values for STARTS_WITH operator by adding suffix wildcard
		 * @param value The string value to process
		 * @return The processed string value with suffix wildcard
		 */
		public override String processStringValue(String value) {
			return '\'' + this.escapeLikeValue(value) + '%\'';
		}
	}

	/** @description Represents a subquery for use in SELECT clauses, using child relationship names */
	global class Subquery extends Soql.InnerQuery {
		/** @description The child relationship the FROM clause renders, ex: `Contacts` */
		private String relationshipName;

		/**
		 * @description Constructor that creates a subquery from a child relationship
		 * @param relationship The child relationship to query
		 */
		global Subquery(Schema.ChildRelationship relationship) {
			this.applyRelationship(relationship);
		}

		/**
		 * @description Constructor that creates a subquery from a lookup field on the child object
		 * @param lookupFieldOnChildObject The lookup field on the child object
		 */
		global Subquery(SObjectField lookupFieldOnChildObject) {
			Schema.ChildRelationship relationship = DatabaseLayer.Utils.ChildRelationships.getChildRelationshipFrom(
				lookupFieldOnChildObject
			);
			this.applyRelationship(relationship);
		}

		/**
		 * @description Gets the FROM clause using the child relationship name
		 * @return The child relationship name for the FROM clause
		 */
		global override String getFrom() {
			return this.relationshipName;
		}

		/**
		 * @description Queries the relationship's child object, selecting its Id
		 * The child object is the entity selectAll expands; getFrom renders the relationship name instead
		 * @param relationship The child relationship to query
		 */
		private void applyRelationship(Schema.ChildRelationship relationship) {
			SObjectType childObjectType = relationship?.getChildSObject();
			this.setFrom(childObjectType);
			this.addSelect(ID_REFERENCE);
			this.relationshipName = relationship?.getRelationshipName();
		}
	}

	/** @description Represents a TYPEOF clause for polymorphic field queries in SOQL */
	global class TypeOf implements Soql.Selectable {
		/** @description The fields to select for any other type, or null to render no ELSE */
		private List<String> elseFields;
		/** @description The polymorphic relationship, ex: `What` */
		private String relationshipName;
		/** @description The rendered WHEN clauses, in order */
		private List<String> whenClauses;

		/**
		 * @description Constructor for TypeOf with relationship name
		 * @param relationshipName The polymorphic field name to query
		 */
		global TypeOf(String relationshipName) {
			this.relationshipName = relationshipName;
			this.whenClauses = new List<String>{};
		}

		/**
		 * @description Constructor for TypeOf with SObjectField
		 * @param field The polymorphic SObjectField to query
		 */
		global TypeOf(SObjectField field) {
			this(field?.getDescribe()?.getRelationshipName());
		}

		/**
		 * @description Constructor for TypeOf with parent field
		 * @param field The polymorphic parent field to query
		 */
		global TypeOf(Soql.ParentField field) {
			this(field?.getRelationshipName());
		}

		/**
		 * @description Adds a WHEN clause and returns a builder for specifying fields
		 * @param objectType The SObjectType to match in the WHEN clause
		 * @return A WhenClause builder for specifying the fields to select
		 */
		global Soql.WhenClause when(SObjectType objectType) {
			return new Soql.WhenClause(this, objectType);
		}

		/**
		 * @description Adds an ELSE clause with multiple field names
		 * @param fieldNames List of field names to select in the ELSE clause
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(List<String> fieldNames) {
			this.elseFields = fieldNames;
			return this;
		}

		/**
		 * @description Adds an ELSE clause with up to 5 field names
		 * @param field1 First field name
		 * @param field2 Second field name
		 * @param field3 Third field name
		 * @param field4 Fourth field name
		 * @param field5 Fifth field name
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(String field1, String field2, String field3, String field4, String field5) {
			List<String> fieldNames = new List<String>{ field1, field2, field3, field4, field5 };
			List<String> nonBlankFieldNames = this.removeBlankFields(fieldNames);
			return this.elseSelect(nonBlankFieldNames);
		}

		/**
		 * @description Adds an ELSE clause with 4 field names
		 * @param field1 First field name
		 * @param field2 Second field name
		 * @param field3 Third field name
		 * @param field4 Fourth field name
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(String field1, String field2, String field3, String field4) {
			return this.elseSelect(field1, field2, field3, field4, null);
		}

		/**
		 * @description Adds an ELSE clause with 3 field names
		 * @param field1 First field name
		 * @param field2 Second field name
		 * @param field3 Third field name
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(String field1, String field2, String field3) {
			return this.elseSelect(field1, field2, field3, null);
		}

		/**
		 * @description Adds an ELSE clause with 2 field names
		 * @param field1 First field name
		 * @param field2 Second field name
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(String field1, String field2) {
			return this.elseSelect(field1, field2, null);
		}

		/**
		 * @description Adds an ELSE clause with a single field name
		 * @param fieldName The field name to select in the ELSE clause
		 * @return This TypeOf instance for method chaining
		 */
		global Soql.TypeOf elseSelect(String fieldName) {
			return this.elseSelect(fieldName, null);
		}

		/**
		 * @description Renders the clause
		 * @return The clause, ex: `TYPEOF What WHEN Account THEN Name ELSE Id END`
		 */
		global override String toString() {
			List<String> parts = new List<String>{};
			parts?.add('TYPEOF ' + this.relationshipName);
			parts?.addAll(this.whenClauses);
			if (this.elseFields?.isEmpty() == false) {
				String joinedFieldNames = String.join(this.elseFields, ', ');
				parts?.add('ELSE ' + joinedFieldNames);
			}
			parts?.add('END');
			return String.join(parts, ' ');
		}

		/**
		 * @description Adds a WHEN clause; private, so callers add one through {@link Soql.WhenClause}
		 * @param objectType The SObjectType for this WHEN clause
		 * @param fieldNames List of field names to select
		 */
		private void addWhenClause(SObjectType objectType, List<String> fieldNames) {
			String joinedFieldNames = String.join(fieldNames, ', ');
			this.whenClauses?.add('WHEN ' + objectType + ' THEN ' + joinedFieldNames);
		}

		/**
		 * @description Drops blank field names, which the shorter elseSelect overloads pass as null
		 * @param fieldNames The field names
		 * @return The field names that aren't blank, in order
		 */
		private List<String> removeBlankFields(List<String> fieldNames) {
			List<String> nonBlankFieldNames = new List<String>{};
			for (String fieldName : fieldNames) {
				this.addNonBlankFieldName(nonBlankFieldNames, fieldName);
			}
			return nonBlankFieldNames;
		}

		/**
		 * @description Keeps a field name unless it's blank
		 * @param nonBlankFieldNames The field names kept so far
		 * @param fieldName The field name, or null for an unused elseSelect slot
		 */
		private void addNonBlankFieldName(List<String> nonBlankFieldNames, String fieldName) {
			if (String.isNotBlank(fieldName)) {
				nonBlankFieldNames?.add(fieldName);
			}
		}
	}

	/** @description Builder for WHEN clauses in TYPEOF queries */
	global class WhenClause {
		/** @description The clause this WHEN belongs to, which thenSelect returns for chaining */
		private Soql.TypeOf parent;
		/** @description The type this WHEN matches */
		private SObjectType objectType;

		/**
		 * @description Constructor for WhenClause builder
		 * @param parent The parent TypeOf instance
		 * @param objectType The SObjectType for this WHEN clause
		 */
		private WhenClause(Soql.TypeOf parent, SObjectType objectType) {
			this.parent = parent;
			this.objectType = objectType;
		}

		/**
		 * @description Specifies fields to select for this WHEN clause using a list of SObjectFields
		 * @param fields List of SObjectFields to select
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(List<SObjectField> fields) {
			return this.selectFields(fields);
		}

		/**
		 * @description Specifies up to 5 SObjectFields to select for this WHEN clause
		 * @param field1 First SObjectField
		 * @param field2 Second SObjectField
		 * @param field3 Third SObjectField
		 * @param field4 Fourth SObjectField
		 * @param field5 Fifth SObjectField
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(
			SObjectField field1,
			SObjectField field2,
			SObjectField field3,
			SObjectField field4,
			SObjectField field5
		) {
			return this.thenSelect(new List<SObjectField>{ field1, field2, field3, field4, field5 });
		}

		/**
		 * @description Specifies 4 SObjectFields to select for this WHEN clause
		 * @param field1 First SObjectField
		 * @param field2 Second SObjectField
		 * @param field3 Third SObjectField
		 * @param field4 Fourth SObjectField
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(
			SObjectField field1,
			SObjectField field2,
			SObjectField field3,
			SObjectField field4
		) {
			return this.thenSelect(field1, field2, field3, field4, null);
		}

		/**
		 * @description Specifies 3 SObjectFields to select for this WHEN clause
		 * @param field1 First SObjectField
		 * @param field2 Second SObjectField
		 * @param field3 Third SObjectField
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(SObjectField field1, SObjectField field2, SObjectField field3) {
			return this.thenSelect(field1, field2, field3, null);
		}

		/**
		 * @description Specifies 2 SObjectFields to select for this WHEN clause
		 * @param field1 First SObjectField
		 * @param field2 Second SObjectField
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(SObjectField field1, SObjectField field2) {
			return this.thenSelect(field1, field2, null);
		}

		/**
		 * @description Specifies 1 SObjectField to select for this WHEN clause
		 * @param field The SObjectField to select
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(SObjectField field) {
			return this.thenSelect(field, null);
		}

		/**
		 * @description Specifies fields to select for this WHEN clause using a list of Soql.Selectables
		 * @param fields List of Soql.Selectables to select
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(List<Soql.Selectable> fields) {
			return this.selectFields(fields);
		}

		/**
		 * @description Specifies up to 5 Soql.Selectables to select for this WHEN clause
		 * @param field1 First Soql.Selectable
		 * @param field2 Second Soql.Selectable
		 * @param field3 Third Soql.Selectable
		 * @param field4 Fourth Soql.Selectable
		 * @param field5 Fifth Soql.Selectable
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(
			Soql.Selectable field1,
			Soql.Selectable field2,
			Soql.Selectable field3,
			Soql.Selectable field4,
			Soql.Selectable field5
		) {
			return this.thenSelect(new List<Soql.Selectable>{ field1, field2, field3, field4, field5 });
		}

		/**
		 * @description Specifies 4 Soql.Selectables to select for this WHEN clause
		 * @param field1 First Soql.Selectable
		 * @param field2 Second Soql.Selectable
		 * @param field3 Third Soql.Selectable
		 * @param field4 Fourth Soql.Selectable
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(
			Soql.Selectable field1,
			Soql.Selectable field2,
			Soql.Selectable field3,
			Soql.Selectable field4
		) {
			return this.thenSelect(field1, field2, field3, field4, null);
		}

		/**
		 * @description Specifies 3 Soql.Selectables to select for this WHEN clause
		 * @param field1 First Soql.Selectable
		 * @param field2 Second Soql.Selectable
		 * @param field3 Third Soql.Selectable
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(Soql.Selectable field1, Soql.Selectable field2, Soql.Selectable field3) {
			return this.thenSelect(field1, field2, field3, null);
		}

		/**
		 * @description Specifies 2 Soql.Selectables to select for this WHEN clause
		 * @param field1 First Soql.Selectable
		 * @param field2 Second Soql.Selectable
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(Soql.Selectable field1, Soql.Selectable field2) {
			return this.thenSelect(field1, field2, null);
		}

		/**
		 * @description Specifies 1 Soql.Selectable to select for this WHEN clause
		 * @param field The Soql.Selectable to select
		 * @return The parent TypeOf instance for continued chaining
		 */
		global Soql.TypeOf thenSelect(Soql.Selectable field) {
			return this.thenSelect(field, null);
		}

		/**
		 * @description Adds this WHEN clause to the parent with the fields' names
		 * @param fields SObjectFields or Soql.Selectables to select
		 * @return The parent TypeOf instance for continued chaining
		 */
		private Soql.TypeOf selectFields(List<Object> fields) {
			List<String> fieldNames = this.toFieldNames(fields);
			this.parent?.addWhenClause(this.objectType, fieldNames);
			return this.parent;
		}

		/**
		 * @description Gets each field's name, skipping null fields, which the shorter thenSelect overloads pass
		 * @param fields SObjectFields or Soql.Selectables
		 * @return The field names, in order
		 */
		private List<String> toFieldNames(List<Object> fields) {
			List<String> fieldNames = new List<String>{};
			for (Object field : fields) {
				this.addFieldName(fieldNames, field);
			}
			return fieldNames;
		}

		/**
		 * @description Adds a field's name, skipping a null field, since String.valueOf renders null as `null`
		 * @param fieldNames The field names so far
		 * @param field An SObjectField or Soql.Selectable, or null for an unused thenSelect slot
		 */
		private void addFieldName(List<String> fieldNames, Object field) {
			if (field != null) {
				String fieldName = String.valueOf(field);
				fieldNames?.add(fieldName);
			}
		}
	}

	/**
	 * @description Pending {@link Builder.selectAll} requests, for the queried object or for parents through lookups
	 * USER_MODE omits fields the running user can't read, since USER_MODE SOQL rejects the whole query for one
	 */
	private class SelectAll {
		/** @description Clauses deselected after these requests */
		private Set<String> exclusions;
		/** @description Whether a request asked for every field of the queried object */
		private Boolean includesQueriedObject;
		/** @description Each request's lookups to its parent */
		private List<Soql.ParentField> lookupFields;
		/** @description Each request's relationship path, or null for a request by lookup field */
		private List<String> lookupPaths;

		/** @description Starts with no requests */
		public SelectAll() {
			this.exclusions = new Set<String>{};
			this.includesQueriedObject = false;
			this.lookupFields = new List<Soql.ParentField>{};
			this.lookupPaths = new List<String>{};
		}

		/**
		 * @description Leaves a clause out of the expansion
		 * @param clause The clause, ex: `Name` or `Contact.Account.Name`
		 */
		public void exclude(String clause) {
			this.exclusions?.add(clause);
		}

		/**
		 * @description Stops leaving out a clause that an earlier deselect excluded
		 * @param clause The clause, ex: `Name` or `Contact.Account.Name`
		 */
		public void include(String clause) {
			this.exclusions?.remove(clause);
		}

		/** @description Requests every field of the queried object */
		public void addQueriedObject() {
			this.includesQueriedObject = true;
			this.reinclude('');
		}

		/**
		 * @description Requests every field of the parent at the end of a chain of lookups, or of a relationship path
		 * The expansion follows a path from the query's object then, since setFrom can change it after this request
		 * @param lookupField The lookups from the queried object to the parent, ex: Case.ContactId, Contact.AccountId
		 * @param relationshipPath The path, ex: 'Contact.Account', or null to keep the lookups as given
		 * @throws System.IllegalArgumentException When a field in the chain isn't a lookup
		 */
		public void addParent(Soql.ParentField lookupField, String relationshipPath) {
			this.validateLookups(lookupField);
			this.lookupFields?.add(lookupField);
			this.lookupPaths?.add(relationshipPath);
			String prefix = lookupField?.getRelationshipName() + '.';
			this.reinclude(prefix);
		}

		/**
		 * @description Requests every field of the parent at the end of a relationship path
		 * Checks the path against the queried object now; the expansion follows it from the query's object then
		 * @param entity The queried object, ex: 'Case'
		 * @param relationshipPath The path, ex: 'Contact.Account'
		 * @throws System.IllegalArgumentException When the path is blank, or a relationship doesn't exist
		 */
		public void addPath(String entity, String relationshipPath) {
			Soql.ParentField lookupField = this.toLookupField(entity, relationshipPath);
			this.addParent(lookupField, relationshipPath);
		}

		/**
		 * @description Expands every request into SELECT clauses
		 * @param entity The queried object
		 * @param accessLevel The query's access level
		 * @return The clauses, ex: `Name` or `Contact.Account.Name`
		 */
		public List<String> expand(String entity, System.AccessLevel accessLevel) {
			Boolean isSystemMode = accessLevel == System.AccessLevel.SYSTEM_MODE;
			List<String> clauses = this.includesQueriedObject
				? this.expandObject(entity, '', isSystemMode)
				: new List<String>{};
			List<String> parentClauses = this.expandParents(entity, isSystemMode);
			clauses?.addAll(parentClauses);
			return clauses;
		}

		/**
		 * @description Stops excluding the requested object's fields, so selectAll after deselect selects them again
		 * Fields of other objects stay excluded
		 * @param prefix The relationships to the requested object, ex: 'Contact.'; blank for the queried object
		 */
		private void reinclude(String prefix) {
			for (String clause : this.exclusions?.clone()) {
				this.reincludeClause(clause, prefix);
			}
		}

		/**
		 * @description Stops excluding a clause when it's a field of the requested object
		 * @param clause The excluded clause, ex: `Contact.Name`
		 * @param prefix The relationships to the requested object, ex: 'Contact.'; blank for the queried object
		 */
		private void reincludeClause(String clause, String prefix) {
			String fieldName = clause?.removeStart(prefix);
			Boolean isRequested = clause?.startsWith(prefix) == true && fieldName?.contains('.') == false;
			if (isRequested) {
				this.exclusions?.remove(clause);
			}
		}

		/**
		 * @description Expands each requested parent into SELECT clauses
		 * @param entity The queried object
		 * @param isSystemMode Whether the query ignores field-level security
		 * @return The parents' clauses
		 */
		private List<String> expandParents(String entity, Boolean isSystemMode) {
			List<String> clauses = new List<String>{};
			for (Integer index = 0; index < this.lookupFields?.size(); index++) {
				List<String> parentClauses = this.expandRequest(index, entity, isSystemMode);
				clauses?.addAll(parentClauses);
			}
			return clauses;
		}

		/**
		 * @description Expands one requested parent into SELECT clauses
		 * @param index The request
		 * @param entity The queried object
		 * @param isSystemMode Whether the query ignores field-level security
		 * @return The parent's clauses
		 */
		private List<String> expandRequest(Integer index, String entity, Boolean isSystemMode) {
			Soql.ParentField lookupField = this.resolveLookupField(index, entity);
			return this.expandParent(lookupField, isSystemMode);
		}

		/**
		 * @description Finds a request's lookups, following a relationship path from the queried object
		 * @param index The request
		 * @param entity The queried object
		 * @return The lookups to the parent
		 * @throws System.IllegalArgumentException When the object has no such relationship
		 */
		private Soql.ParentField resolveLookupField(Integer index, String entity) {
			String relationshipPath = this.lookupPaths?.get(index);
			return (relationshipPath == null)
				? this.lookupFields?.get(index)
				: this.toLookupField(entity, relationshipPath);
		}

		/**
		 * @description Finds the lookups a relationship path names from an object
		 * @param entity The object, ex: 'Case'
		 * @param relationshipPath Relationship names joined by dots, in any case, ex: 'Contact.Account'
		 * @return The lookups, or null for a blank path, which validateLookups rejects
		 * @throws System.IllegalArgumentException When a relationship doesn't exist
		 */
		private Soql.ParentField toLookupField(String entity, String relationshipPath) {
			DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(entity);
			List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(objectDescribe, relationshipPath);
			return (lookups?.isEmpty() == false) ? new Soql.ParentField(lookups) : null;
		}

		/**
		 * @description Expands a parent into SELECT clauses, through its relationships, ex: `Contact.Account.Name`
		 * USER_MODE can't follow a lookup the running user can't read, so a parent behind one adds no clauses
		 * @param lookupField The lookups to the parent
		 * @param isSystemMode Whether the query ignores field-level security
		 * @return The parent's clauses
		 */
		private List<String> expandParent(Soql.ParentField lookupField, Boolean isSystemMode) {
			String prefix = lookupField?.getRelationshipName() + '.';
			String entityName = this.findParentEntity(lookupField);
			List<SObjectField> lookups = lookupField?.fieldChain;
			Boolean isReachable = isSystemMode || this.filterAccessible(lookups)?.size() == lookups?.size();
			return isReachable ? this.expandObject(entityName, prefix, isSystemMode) : new List<String>{};
		}

		/**
		 * @description Prefixes each of an object's readable fields with the relationships to it, except excluded ones
		 * @param entityName The object
		 * @param prefix The relationships to the object, ex: 'Contact.Account.'; blank for the queried object
		 * @param isSystemMode Whether the query ignores field-level security
		 * @return The object's clauses
		 */
		private List<String> expandObject(String entityName, String prefix, Boolean isSystemMode) {
			List<String> clauses = new List<String>{};
			List<SObjectField> readableFields = this.getReadableFields(entityName, isSystemMode);
			for (SObjectField field : readableFields) {
				this.addIncludedClause(clauses, prefix, field);
			}
			return clauses;
		}

		/**
		 * @description Adds a field's clause unless a deselect after the request excluded it
		 * @param clauses The object's clauses so far
		 * @param prefix The relationships to the object, ex: 'Contact.Account.'; blank for the queried object
		 * @param field The field
		 */
		private void addIncludedClause(List<String> clauses, String prefix, SObjectField field) {
			String clause = prefix + field;
			if (this.exclusions?.contains(clause) == false) {
				clauses?.add(clause);
			}
		}

		/**
		 * @description Lists the fields the query can select: all in system mode, else those the running user can read
		 * @param entityName The object
		 * @param isSystemMode Whether the query ignores field-level security
		 * @return The fields
		 */
		private List<SObjectField> getReadableFields(String entityName, Boolean isSystemMode) {
			List<SObjectField> allFields = this.getAllFields(entityName);
			return isSystemMode ? allFields : this.filterAccessible(allFields);
		}

		/**
		 * @description Keeps the fields the running user can read
		 * @param fields The fields to check
		 * @return The readable fields
		 */
		private List<SObjectField> filterAccessible(List<SObjectField> fields) {
			List<SObjectField> accessibleFields = new List<SObjectField>{};
			for (SObjectField field : fields) {
				this.addAccessibleField(accessibleFields, field);
			}
			return accessibleFields;
		}

		/**
		 * @description Adds a field when the running user can read it
		 * @param accessibleFields The readable fields so far
		 * @param field The field to check
		 */
		private void addAccessibleField(List<SObjectField> accessibleFields, SObjectField field) {
			if (field?.getDescribe()?.isAccessible() == true) {
				accessibleFields?.add(field);
			}
		}

		/**
		 * @description Returns every field defined on an object
		 * @param entityName The object
		 * @return All fields on the object, or an empty list if it cannot be described
		 */
		private List<SObjectField> getAllFields(String entityName) {
			DescribeSObjectResult objectDescribe = DatabaseLayer.Utils.Schema.describeObject(entityName);
			return objectDescribe?.fields?.getMap()?.values() ?? new List<SObjectField>{};
		}

		/**
		 * @description Finds the object at the end of a chain of lookups
		 * @param lookupField The lookups to the object
		 * @return The object's name: 'Name' for a polymorphic lookup, whose fields SOQL allows without TYPEOF
		 */
		private String findParentEntity(Soql.ParentField lookupField) {
			List<SObjectField> lookups = lookupField?.fieldChain;
			Integer lastIndex = lookups?.size() - 1;
			DescribeFieldResult lookupDescribe = lookups?.get(lastIndex)?.getDescribe();
			return DatabaseLayer.Utils.Schema.toEntityName(lookupDescribe);
		}

		/**
		 * @description Rejects a chain with a field that isn't a lookup, which has no fields to select
		 * @param lookupField The chain to check
		 * @throws System.IllegalArgumentException When a field isn't a lookup, or there's no chain
		 */
		private void validateLookups(Soql.ParentField lookupField) {
			List<SObjectField> lookups = lookupField?.fieldChain ?? new List<SObjectField>{ null };
			for (SObjectField lookup : lookups) {
				this.validateLookup(lookup);
			}
		}

		/**
		 * @description Rejects a field that isn't a lookup
		 * @param field The field to check
		 * @throws System.IllegalArgumentException When the field isn't a lookup
		 */
		private void validateLookup(SObjectField field) {
			String relationshipName = field?.getDescribe()?.getRelationshipName();
			if (String.isBlank(relationshipName)) {
				String message = 'selectAll takes lookup fields, not ' + field;
				System.IllegalArgumentException error = new System.IllegalArgumentException(message);
				throw error;
			}
		}
	}
}
