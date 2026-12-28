/**
 * @description Flow action that queries via `DatabaseLayer.Soql`, with parent fields, access levels, and flow resources
 * See `InvocableSoql.Planner` for how a bulk run shares queries
 */
public inherited sharing class InvocableSoql {
	// **** CONSTANTS **** //
	/** @description Ends a stored field that selects every field of its object, ex: "*" or "Account.Owner.*" */
	public static final String ALL_FIELDS = '*';
	/** @description Starts each condition's bind name, ex: `bind0` */
	private static final String BIND_PREFIX = 'bind';
	/** @description Stands in for the WHERE clause in a rendered query; braces can't appear in a field name */
	private static final String WHERE_PLACEHOLDER = '{where}';
	/**
	 * @description Only condition numbers, AND, OR, NOT, and parentheses, so custom logic can't add SOQL
	 * `\d`, not `\d+`: `\d+` in a repeated group backtracks exponentially on long digit runs
	 */
	private static final Pattern CUSTOM_LOGIC_PATTERN = Pattern.compile('(?i)^(\\s|\\d|AND|OR|NOT|\\(|\\))*$');
	/** @description Operators that bind a collection, which SOQL can't bind as null */
	private static final Set<String> COLLECTION_OPERATORS = new Set<String>{ 'IN', 'NOT_IN' };
	/** @description SOQL can't bind INCLUDES or EXCLUDES values, so they're literals only */
	private static final Set<String> LITERAL_OPERATORS = new Set<String>{ 'EXCLUDES', 'INCLUDES' };
	/** @description The most rows SOQL's OFFSET can skip */
	private static final Integer MAX_OFFSET = 2000;
	/** @description Ordered as days since this date, so dates compare as numbers */
	private static final Date EPOCH = Date.newInstance(1970, 1, 1);
	/** @description Operators Apex checks by key: whether the field's value is, or isn't, one of the values */
	private static final Set<String> KEY_OPERATORS = new Set<String>{ 'EQUALS', 'IN', 'NOT_EQUALS', 'NOT_IN' };
	/** @description Starts the label Salesforce gives some Feed and History objects when it has none */
	private static final String MISSING_LABEL_PREFIX = '__MISSING LABEL__';
	/** @description Matches no variants; shared, so it's never changed */
	private static final Set<Integer> NO_POSITIONS = new Set<Integer>{};
	/** @description Field types Apex orders like SOQL; text follows SOQL's sort order, which Apex can't reproduce */
	private static final Set<Type> ORDERED_TYPES = new Set<Type>{
		Date.class,
		DateTime.class,
		Decimal.class,
		Integer.class,
		Long.class,
		Time.class
	};
	/** @description Operators Apex checks against a bound, for `ORDERED_TYPES` only */
	private static final Set<String> RANGE_OPERATORS = new Set<String>{
		'GREATER_OR_EQUAL',
		'GREATER_THAN',
		'LESS_OR_EQUAL',
		'LESS_THAN'
	};
	/** @description Takes true or false, like Get Records: false finds the records whose field has a value */
	private static final String NULL_CHECK = 'IS_NULL';
	/** @description Splits condition logic into numbers, AND, OR, NOT, and parentheses */
	private static final Pattern TOKEN_PATTERN = Pattern.compile('(?i)\\d+|AND|OR|NOT|\\(|\\)');
	/** @description Each operator's SOQL token */
	private static final Map<String, String> OPERATOR_TOKENS = new Map<String, String>{
		'CONTAINS' => 'LIKE',
		'ENDS_WITH' => 'LIKE',
		'EQUALS' => '=',
		'EXCLUDES' => 'EXCLUDES',
		'GREATER_OR_EQUAL' => '>=',
		'GREATER_THAN' => '>',
		'IN' => 'IN',
		'INCLUDES' => 'INCLUDES',
		'IS_NULL' => '=',
		'LESS_OR_EQUAL' => '<=',
		'LESS_THAN' => '<',
		'LIKE' => 'LIKE',
		'NOT_EQUALS' => '!=',
		'NOT_IN' => 'NOT IN',
		'STARTS_WITH' => 'LIKE'
	};
	/** @description SOQL binds are strictly typed, ex: a Decimal can't bind to an Integer field; the rest are text */
	private static final Map<Schema.DisplayType, Type> VALUE_TYPES = new Map<Schema.DisplayType, Type>{
		Schema.DisplayType.BOOLEAN => Boolean.class,
		Schema.DisplayType.CURRENCY => Decimal.class,
		Schema.DisplayType.DATE => Date.class,
		Schema.DisplayType.DATETIME => DateTime.class,
		Schema.DisplayType.DOUBLE => Decimal.class,
		Schema.DisplayType.ID => Id.class,
		Schema.DisplayType.INTEGER => Integer.class,
		Schema.DisplayType.LONG => Long.class,
		Schema.DisplayType.PERCENT => Decimal.class,
		Schema.DisplayType.REFERENCE => Id.class,
		Schema.DisplayType.TIME => Time.class
	};
	/** @description Opts the org into SYSTEM_MODE; off by default, see `InvocableSoql.Planner.addInput` */
	private static final String SYSTEM_MODE_PARAMETER = 'InvocableSoqlSystemMode';
	/** @description Opts into SYSTEM_MODE without sharing; off by default, see `InvocableSoql.Batch.runQuery` */
	private static final String WITHOUT_SHARING_PARAMETER = 'InvocableSoqlSystemModeWithoutSharing';

	// **** PUBLIC **** //
	/**
	 * @description Runs each interview's query, sharing queries across interviews, so a bulk run spends few queries
	 * @param inputs One input per flow interview
	 * @return One output per input, in the same order
	 */
	@InvocableMethod(
		category='Database Layer'
		configurationEditor='c-soql-query-editor'
		description='Get records that meet conditions, with parent fields, control over the access level, and values from flow resources.'
		iconName='slds:standard:record_lookup'
		label='SOQL: Get Record(s)'
	)
	public static List<InvocableSoql.Output> invoke(List<InvocableSoql.Input> inputs) {
		return new InvocableSoql.Planner()?.run(inputs);
	}

	/**
	 * @description Lists the objects the action's editor offers, like Get Records
	 * DEFERRED skips each object's fields and child relationships, which the list doesn't need
	 * @return The running user's queryable objects
	 */
	@AuraEnabled(cacheable=true)
	public static List<InvocableSoql.ObjectOption> getObjects() {
		List<InvocableSoql.ObjectOption> options = new List<InvocableSoql.ObjectOption>{};
		for (SObjectType objectType : Schema.getGlobalDescribe()?.values()) {
			InvocableSoql.addObjectOption(options, objectType);
		}
		return options;
	}

	/**
	 * @description Tells the action's editor whether SYSTEM_MODE ignores sharing, so it can label the access level
	 * Not cacheable, so the label follows a change to the parameter without reloading Flow Builder
	 * @return True when the org opts in through the `InvocableSoqlSystemModeWithoutSharing` parameter
	 */
	@AuraEnabled
	public static Boolean isSystemModeWithoutSharing() {
		return DatabaseLayer.Utils?.isParameterEnabled(InvocableSoql.WITHOUT_SHARING_PARAMETER) == true;
	}

	/**
	 * @description Lists an object's fields for the action's editor, with what it needs to offer them
	 * Types pick operators and values, relationships drill into parent fields, and picklists list values
	 * @param objectApiName The object, ex: "Contact"
	 * @return The running user's accessible fields
	 * @throws System.AuraHandledException When the object doesn't exist
	 */
	@AuraEnabled(cacheable=true)
	public static List<InvocableSoql.FieldOption> getFields(String objectApiName) {
		List<InvocableSoql.FieldOption> options = new List<InvocableSoql.FieldOption>{};
		for (SObjectField field : DatabaseLayer.Utils.Schema.describeFields(objectApiName)) {
			InvocableSoql.addFieldOption(options, field, objectApiName);
		}
		return options;
	}

	// **** PRIVATE **** //
	/**
	 * @description Offers an object only if the running user can query it, and Salesforce hasn't hidden it
	 * @param options The objects so far, which receive this one
	 * @param objectType The object
	 */
	private static void addObjectOption(List<InvocableSoql.ObjectOption> options, SObjectType objectType) {
		DescribeSObjectResult describe = DatabaseLayer.Utils.Schema.describeObject(objectType);
		if (describe?.isQueryable() == true && describe?.isDeprecatedAndHidden() == false) {
			InvocableSoql.ObjectOption option = new InvocableSoql.ObjectOption(describe);
			options?.add(option);
		}
	}

	/**
	 * @description Offers a field only if the running user can read it
	 * @param options The fields so far, which receive this one
	 * @param field The field
	 * @param objectApiName The field's object
	 */
	private static void addFieldOption(
		List<InvocableSoql.FieldOption> options,
		SObjectField field,
		String objectApiName
	) {
		DescribeFieldResult describe = field?.getDescribe();
		if (describe?.isAccessible() == true) {
			InvocableSoql.FieldOption option = new InvocableSoql.FieldOption(describe, objectApiName);
			options?.add(option);
		}
	}

	/**
	 * @description How a logic token changes the parenthesis depth
	 * @param token A condition number, AND, OR, NOT, or a parenthesis
	 * @return 1 for an opening parenthesis, -1 for a closing one, and 0 for anything else
	 */
	private static Integer getDepthChange(String token) {
		Integer opening = (token == '(') ? 1 : 0;
		return (token == ')') ? -1 : opening;
	}

	/**
	 * @description Lists the condition numbers for a number of conditions
	 * @param conditionCount The number of conditions
	 * @return The numbers from 1 to the number of conditions
	 */
	private static List<Integer> listConditionNumbers(Integer conditionCount) {
		List<Integer> conditionNumbers = new List<Integer>{};
		for (Integer conditionNumber = 1; conditionNumber <= conditionCount; conditionNumber++) {
			conditionNumbers?.add(conditionNumber);
		}
		return conditionNumbers;
	}

	// **** INNER TYPES **** //
	/** @description A field the editor offers, with what it needs to build conditions on it */
	public class FieldOption {
		/** @description The field's API name */
		@AuraEnabled
		public String apiName;
		/** @description Conditions can only use filterable fields */
		@AuraEnabled
		public Boolean isFilterable;
		/** @description A lookup to several objects, or one SOQL resolves to Name, ex: WhoId, takes any records */
		@AuraEnabled
		public Boolean isPolymorphic;
		/** @description ORDER BY can only use sortable fields */
		@AuraEnabled
		public Boolean isSortable;
		/** @description Shown beside the API name */
		@AuraEnabled
		public String label;
		/** @description Offered as values for picklist conditions; active values only */
		@AuraEnabled
		public List<InvocableSoql.PicklistOption> picklistValues;
		/**
		 * @description The object whose IDs the field holds: a lookup's parent, or the field's own object for its ID
		 * A polymorphic lookup holds the Name object, like Apex
		 */
		@AuraEnabled
		public String referenceTo;
		/** @description The lookup's relationship name, ex: "Account" for AccountId; blank for other fields */
		@AuraEnabled
		public String relationshipName;
		/** @description A `Schema.DisplayType` name, ex: "PICKLIST", which picks the operators and value type */
		@AuraEnabled
		public String type;

		/**
		 * @description Copies the describe details the editor needs
		 * @param describe The field's describe
		 * @param objectApiName The field's object
		 */
		private FieldOption(DescribeFieldResult describe, String objectApiName) {
			String parentName = DatabaseLayer.Utils.Schema.toEntityName(describe);
			this.apiName = describe?.getName();
			this.isFilterable = this.isFilterableField(describe);
			this.isPolymorphic = this.isPolymorphicLookup(describe, parentName);
			this.isSortable = describe?.isSortable();
			this.label = describe?.getLabel();
			this.picklistValues = this.initPicklistOptions(describe);
			this.referenceTo = this.initReferenceTo(describe, objectApiName, parentName);
			this.relationshipName = describe?.getRelationshipName();
			this.type = describe?.getType()?.name();
		}

		/**
		 * @description Describe calls compound fields filterable, but SOQL filters them only with DISTANCE()
		 * @param describe The field's describe
		 * @return Whether conditions can use the field
		 */
		private Boolean isFilterableField(DescribeFieldResult describe) {
			Schema.DisplayType fieldType = describe?.getType();
			Boolean isCompound = fieldType == Schema.DisplayType.ADDRESS || fieldType == Schema.DisplayType.LOCATION;
			return describe?.isFilterable() == true && isCompound == false;
		}

		/**
		 * @description A lookup SOQL resolves to Name drills into an object with no records, so it takes any object's
		 * @param describe The field's describe
		 * @param parentName The object SOQL resolves the lookup to
		 * @return Whether the lookup takes more than one object's records
		 */
		private Boolean isPolymorphicLookup(DescribeFieldResult describe, String parentName) {
			List<SObjectType> parents = describe?.getReferenceTo();
			String firstParent = parents?.isEmpty() == false ? parents?.get(0)?.toString() : null;
			return parents?.size() > 1 || parentName != firstParent;
		}

		/**
		 * @description An ID field holds its own object's IDs; any other field holds the IDs SOQL resolves it to
		 * @param describe The field's describe
		 * @param objectApiName The field's object
		 * @param parentName The object SOQL resolves the field to
		 * @return The object whose IDs the field holds
		 */
		private String initReferenceTo(DescribeFieldResult describe, String objectApiName, String parentName) {
			Boolean isIdField = describe?.getType() == Schema.DisplayType.ID;
			return isIdField ? objectApiName : parentName;
		}

		/**
		 * @description Lists a field's active picklist values
		 * @param describe The field's describe; other fields have no picklist entries
		 * @return The active values, in the field's order
		 */
		private List<InvocableSoql.PicklistOption> initPicklistOptions(DescribeFieldResult describe) {
			List<InvocableSoql.PicklistOption> options = new List<InvocableSoql.PicklistOption>{};
			for (Schema.PicklistEntry entry : describe?.getPicklistValues()) {
				this.addPicklistOption(options, entry);
			}
			return options;
		}

		/**
		 * @description Offers a picklist value only while it's active
		 * @param options The values so far, which receive this one
		 * @param entry A picklist entry
		 */
		private void addPicklistOption(List<InvocableSoql.PicklistOption> options, Schema.PicklistEntry entry) {
			if (entry?.isActive() == true) {
				InvocableSoql.PicklistOption option = new InvocableSoql.PicklistOption(entry);
				options?.add(option);
			}
		}
	}

	/** @description An object the editor offers */
	public class ObjectOption {
		/** @description The object's API name */
		@AuraEnabled
		public String apiName;
		/** @description Shown in the list, like Get Records */
		@AuraEnabled
		public String label;

		/**
		 * @description Copies the describe details the editor needs
		 * @param describe The object's describe
		 */
		@TestVisible
		private ObjectOption(DescribeSObjectResult describe) {
			this.apiName = describe?.getName();
			String describeLabel = describe?.getLabel();
			this.label = this.initLabel(describeLabel);
		}

		/**
		 * @description Labels the object for the editor's list, using its API name when Salesforce has no label for it
		 * @param describeLabel The object's describe label
		 * @return The label to show
		 */
		@TestVisible
		private String initLabel(String describeLabel) {
			Boolean isMissing = describeLabel?.startsWith(InvocableSoql.MISSING_LABEL_PREFIX) == true;
			return isMissing ? this.apiName : describeLabel;
		}
	}

	/** @description A picklist value the editor offers */
	public class PicklistOption {
		/** @description Shown in the list */
		@AuraEnabled
		public String label;
		/** @description Saved in the condition */
		@AuraEnabled
		public String value;

		/**
		 * @description Copies a picklist entry
		 * @param entry The entry
		 */
		private PicklistOption(Schema.PicklistEntry entry) {
			this.label = entry?.getLabel();
			this.value = entry?.getValue();
		}
	}

	/**
	 * @description The query, plus typed slots for its values, since Flow can't pass any type through one input
	 * The editor assigns each resource to a free slot of its type, and the query names the slot
	 */
	public class Input {
		/** @description Text, not an enum, since Flow can't pass System.AccessLevel */
		@InvocableVariable(
			label='Access Level'
			description='USER_MODE (default) enforces the running user\'s object permissions, field-level security, and sharing rules. SYSTEM_MODE, allowed only when the InvocableSoqlSystemMode Database Layer Parameter is true, ignores object permissions and field-level security; the InvocableSoqlSystemModeWithoutSharing parameter decides whether it ignores sharing rules too.'
		)
		public String accessLevel;
		/** @description JSON, read by `InvocableSoql.Query`; the action's editor writes it */
		@InvocableVariable(
			label='Query Definition'
			description='The query to run, as JSON. The action\'s editor writes it.'
			required=true
		)
		public String queryDefinition;
		/** @description A text value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text 1'
			description='A text value for a query condition. The action\'s editor assigns it.'
		)
		public String text1;
		/** @description A text value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text 2'
			description='A text value for a query condition. The action\'s editor assigns it.'
		)
		public String text2;
		/** @description A text value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text 3'
			description='A text value for a query condition. The action\'s editor assigns it.'
		)
		public String text3;
		/** @description A text value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text 4'
			description='A text value for a query condition. The action\'s editor assigns it.'
		)
		public String text4;
		/** @description A text value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text 5'
			description='A text value for a query condition. The action\'s editor assigns it.'
		)
		public String text5;
		/** @description A number value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number 1'
			description='A number value for a query condition. The action\'s editor assigns it.'
		)
		public Decimal number1;
		/** @description A number value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number 2'
			description='A number value for a query condition. The action\'s editor assigns it.'
		)
		public Decimal number2;
		/** @description A number value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number 3'
			description='A number value for a query condition. The action\'s editor assigns it.'
		)
		public Decimal number3;
		/** @description A number value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number 4'
			description='A number value for a query condition. The action\'s editor assigns it.'
		)
		public Decimal number4;
		/** @description A number value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number 5'
			description='A number value for a query condition. The action\'s editor assigns it.'
		)
		public Decimal number5;
		/** @description A date value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date 1'
			description='A date value for a query condition. The action\'s editor assigns it.'
		)
		public Date date1;
		/** @description A date value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date 2'
			description='A date value for a query condition. The action\'s editor assigns it.'
		)
		public Date date2;
		/** @description A date value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date 3'
			description='A date value for a query condition. The action\'s editor assigns it.'
		)
		public Date date3;
		/** @description A date value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date 4'
			description='A date value for a query condition. The action\'s editor assigns it.'
		)
		public Date date4;
		/** @description A date value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date 5'
			description='A date value for a query condition. The action\'s editor assigns it.'
		)
		public Date date5;
		/** @description A date/time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time 1'
			description='A date/time value for a query condition. The action\'s editor assigns it.'
		)
		public DateTime dateTime1;
		/** @description A date/time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time 2'
			description='A date/time value for a query condition. The action\'s editor assigns it.'
		)
		public DateTime dateTime2;
		/** @description A date/time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time 3'
			description='A date/time value for a query condition. The action\'s editor assigns it.'
		)
		public DateTime dateTime3;
		/** @description A date/time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time 4'
			description='A date/time value for a query condition. The action\'s editor assigns it.'
		)
		public DateTime dateTime4;
		/** @description A date/time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time 5'
			description='A date/time value for a query condition. The action\'s editor assigns it.'
		)
		public DateTime dateTime5;
		/** @description A time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Time 1'
			description='A time value for a query condition. The action\'s editor assigns it.'
		)
		public Time time1;
		/** @description A time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Time 2'
			description='A time value for a query condition. The action\'s editor assigns it.'
		)
		public Time time2;
		/** @description A time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Time 3'
			description='A time value for a query condition. The action\'s editor assigns it.'
		)
		public Time time3;
		/** @description A time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Time 4'
			description='A time value for a query condition. The action\'s editor assigns it.'
		)
		public Time time4;
		/** @description A time value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Time 5'
			description='A time value for a query condition. The action\'s editor assigns it.'
		)
		public Time time5;
		/** @description A boolean value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Boolean 1'
			description='A boolean value for a query condition. The action\'s editor assigns it.'
		)
		public Boolean boolean1;
		/** @description A boolean value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Boolean 2'
			description='A boolean value for a query condition. The action\'s editor assigns it.'
		)
		public Boolean boolean2;
		/** @description A boolean value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Boolean 3'
			description='A boolean value for a query condition. The action\'s editor assigns it.'
		)
		public Boolean boolean3;
		/** @description A boolean value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Boolean 4'
			description='A boolean value for a query condition. The action\'s editor assigns it.'
		)
		public Boolean boolean4;
		/** @description A boolean value for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Boolean 5'
			description='A boolean value for a query condition. The action\'s editor assigns it.'
		)
		public Boolean boolean5;
		/** @description A collection of text values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text Collection 1'
			description='A collection of text values for a query condition. The action\'s editor assigns it.'
		)
		public List<String> textCollection1;
		/** @description A collection of text values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text Collection 2'
			description='A collection of text values for a query condition. The action\'s editor assigns it.'
		)
		public List<String> textCollection2;
		/** @description A collection of text values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text Collection 3'
			description='A collection of text values for a query condition. The action\'s editor assigns it.'
		)
		public List<String> textCollection3;
		/** @description A collection of text values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text Collection 4'
			description='A collection of text values for a query condition. The action\'s editor assigns it.'
		)
		public List<String> textCollection4;
		/** @description A collection of text values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Text Collection 5'
			description='A collection of text values for a query condition. The action\'s editor assigns it.'
		)
		public List<String> textCollection5;
		/** @description A collection of number values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number Collection 1'
			description='A collection of number values for a query condition. The action\'s editor assigns it.'
		)
		public List<Decimal> numberCollection1;
		/** @description A collection of number values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number Collection 2'
			description='A collection of number values for a query condition. The action\'s editor assigns it.'
		)
		public List<Decimal> numberCollection2;
		/** @description A collection of number values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number Collection 3'
			description='A collection of number values for a query condition. The action\'s editor assigns it.'
		)
		public List<Decimal> numberCollection3;
		/** @description A collection of number values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number Collection 4'
			description='A collection of number values for a query condition. The action\'s editor assigns it.'
		)
		public List<Decimal> numberCollection4;
		/** @description A collection of number values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Number Collection 5'
			description='A collection of number values for a query condition. The action\'s editor assigns it.'
		)
		public List<Decimal> numberCollection5;
		/** @description A collection of date values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date Collection 1'
			description='A collection of date values for a query condition. The action\'s editor assigns it.'
		)
		public List<Date> dateCollection1;
		/** @description A collection of date values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date Collection 2'
			description='A collection of date values for a query condition. The action\'s editor assigns it.'
		)
		public List<Date> dateCollection2;
		/** @description A collection of date values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date Collection 3'
			description='A collection of date values for a query condition. The action\'s editor assigns it.'
		)
		public List<Date> dateCollection3;
		/** @description A collection of date values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date Collection 4'
			description='A collection of date values for a query condition. The action\'s editor assigns it.'
		)
		public List<Date> dateCollection4;
		/** @description A collection of date values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date Collection 5'
			description='A collection of date values for a query condition. The action\'s editor assigns it.'
		)
		public List<Date> dateCollection5;
		/** @description A collection of date/time values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time Collection 1'
			description='A collection of date/time values for a query condition. The action\'s editor assigns it.'
		)
		public List<DateTime> dateTimeCollection1;
		/** @description A collection of date/time values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time Collection 2'
			description='A collection of date/time values for a query condition. The action\'s editor assigns it.'
		)
		public List<DateTime> dateTimeCollection2;
		/** @description A collection of date/time values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time Collection 3'
			description='A collection of date/time values for a query condition. The action\'s editor assigns it.'
		)
		public List<DateTime> dateTimeCollection3;
		/** @description A collection of date/time values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time Collection 4'
			description='A collection of date/time values for a query condition. The action\'s editor assigns it.'
		)
		public List<DateTime> dateTimeCollection4;
		/** @description A collection of date/time values for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Date/Time Collection 5'
			description='A collection of date/time values for a query condition. The action\'s editor assigns it.'
		)
		public List<DateTime> dateTimeCollection5;
		/** @description Records matched by their IDs for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Record Collection 1'
			description='A collection of records, matched by their IDs for a query condition. The action\'s editor assigns it.'
		)
		public List<SObject> recordCollection1;
		/** @description Records matched by their IDs for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Record Collection 2'
			description='A collection of records, matched by their IDs for a query condition. The action\'s editor assigns it.'
		)
		public List<SObject> recordCollection2;
		/** @description Records matched by their IDs for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Record Collection 3'
			description='A collection of records, matched by their IDs for a query condition. The action\'s editor assigns it.'
		)
		public List<SObject> recordCollection3;
		/** @description Records matched by their IDs for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Record Collection 4'
			description='A collection of records, matched by their IDs for a query condition. The action\'s editor assigns it.'
		)
		public List<SObject> recordCollection4;
		/** @description Records matched by their IDs for a condition; the action's editor assigns it */
		@InvocableVariable(
			label='Record Collection 5'
			description='A collection of records, matched by their IDs for a query condition. The action\'s editor assigns it.'
		)
		public List<SObject> recordCollection5;

		/**
		 * @description Parses and checks the query from the action's editor, describing its object and condition fields
		 * @return The parsed query
		 * @throws System.IllegalArgumentException When the definition is blank, or names an unknown field or operator
		 */
		@TestVisible
		private InvocableSoql.Query parseQuery() {
			if (String.isNotBlank(this.queryDefinition)) {
				Type queryType = InvocableSoql.Query.class;
				InvocableSoql.Query query = (InvocableSoql.Query) JSON.deserialize(this.queryDefinition, queryType);
				return query?.describe();
			} else {
				IllegalArgumentException error = new IllegalArgumentException('Missing query definition');
				throw error;
			}
		}

		/**
		 * @description Lists every slot by name, since Apex can't read a field by name
		 * Built for each interview, since an Apex caller can change a slot and invoke the same input again
		 * @return Each slot's value, by name
		 */
		private Map<String, Object> initSlotValues() {
			return new Map<String, Object>{
				'text1' => this.text1,
				'text2' => this.text2,
				'text3' => this.text3,
				'text4' => this.text4,
				'text5' => this.text5,
				'number1' => this.number1,
				'number2' => this.number2,
				'number3' => this.number3,
				'number4' => this.number4,
				'number5' => this.number5,
				'date1' => this.date1,
				'date2' => this.date2,
				'date3' => this.date3,
				'date4' => this.date4,
				'date5' => this.date5,
				'dateTime1' => this.dateTime1,
				'dateTime2' => this.dateTime2,
				'dateTime3' => this.dateTime3,
				'dateTime4' => this.dateTime4,
				'dateTime5' => this.dateTime5,
				'time1' => this.time1,
				'time2' => this.time2,
				'time3' => this.time3,
				'time4' => this.time4,
				'time5' => this.time5,
				'boolean1' => this.boolean1,
				'boolean2' => this.boolean2,
				'boolean3' => this.boolean3,
				'boolean4' => this.boolean4,
				'boolean5' => this.boolean5,
				'textCollection1' => this.textCollection1,
				'textCollection2' => this.textCollection2,
				'textCollection3' => this.textCollection3,
				'textCollection4' => this.textCollection4,
				'textCollection5' => this.textCollection5,
				'numberCollection1' => this.numberCollection1,
				'numberCollection2' => this.numberCollection2,
				'numberCollection3' => this.numberCollection3,
				'numberCollection4' => this.numberCollection4,
				'numberCollection5' => this.numberCollection5,
				'dateCollection1' => this.dateCollection1,
				'dateCollection2' => this.dateCollection2,
				'dateCollection3' => this.dateCollection3,
				'dateCollection4' => this.dateCollection4,
				'dateCollection5' => this.dateCollection5,
				'dateTimeCollection1' => this.dateTimeCollection1,
				'dateTimeCollection2' => this.dateTimeCollection2,
				'dateTimeCollection3' => this.dateTimeCollection3,
				'dateTimeCollection4' => this.dateTimeCollection4,
				'dateTimeCollection5' => this.dateTimeCollection5,
				'recordCollection1' => this.recordCollection1,
				'recordCollection2' => this.recordCollection2,
				'recordCollection3' => this.recordCollection3,
				'recordCollection4' => this.recordCollection4,
				'recordCollection5' => this.recordCollection5
			};
		}
	}

	/** @description Single and collection variants of the results, so flows of either shape can use them directly */
	public class Output {
		/** @description The query as it ran for this interview, since Flow's debug panel can't show binds */
		@InvocableVariable(
			label='Query String'
			description='The query, with this interview\'s values filled in. For debugging only: the action binds values instead of running this text.'
		)
		public String queryString;
		/** @description Lets single-record flows use the record without a collection */
		@InvocableVariable(label='Record' description='The first record found, or blank if none were found.')
		public SObject record;
		/** @description Empty, not null, when nothing matches, so flows can loop or count without a null check */
		@InvocableVariable(label='Records' description='The records found, in query order.')
		public List<SObject> records;

		/** @description Invocable variable classes need an accessible no-arg constructor */
		public Output() {
			this.records = new List<SObject>{};
		}

		/**
		 * @description Shares the records with interviews that ran the same query
		 * Safe, since Flow copies each output into its interview's own variables
		 * @param records The records found for this interview
		 * @param queryString This interview's query, with its values filled in
		 */
		public Output(List<SObject> records, String queryString) {
			this();
			this.queryString = queryString;
			this.records = records ?? this.records;
			this.record = this.initRecord();
		}

		/**
		 * @description Picks the record single-record flows use
		 * @return The first record, or null when none were found
		 */
		private SObject initRecord() {
			return this.records?.isEmpty() == false ? this.records?.get(0) : null;
		}
	}

	/**
	 * @description A `SOQL: Get Record(s)` query, parsed from the JSON its editor writes
	 * Builds the query, binding every value, and resolves each interview's values for it
	 */
	public class Query {
		/** @description Filters, combined by `conditionLogic` */
		public List<InvocableSoql.Condition> conditions;
		/** @description Blank or AND (default) for all conditions, OR for any, or custom, ex: "1 AND (2 OR 3)" */
		public String conditionLogic;
		/**
		 * @description Field API names to select, including parent fields, ex: "Account.Owner.Name"
		 * Id is implied, except on objects that reject it, ex: UserRecordAccess
		 */
		public List<String> fields;
		/** @description The object to query, ex: "Contact" */
		public String objectApiName;
		/** @description ORDER BY fields, in order */
		public List<InvocableSoql.SortOrder> orderBy;
		/** @description LIMIT, when set */
		public Integer rowLimit;
		/** @description OFFSET, when set */
		public Integer rowOffset;
		/** @description A `Soql.Usage` name, ex: ALL_ROWS or FOR_UPDATE; SOQL allows one at a time */
		public String usage;
		/** @description Each condition's field, in order, for coercing values and splitting merged results */
		private transient List<DescribeFieldResult> conditionFields;
		/** @description Each condition's field path, split once, since a merged query reads it from every row */
		private transient List<List<String>> conditionPaths;
		/** @description The condition logic by condition number, validated once, which each WHERE clause renders */
		private transient InvocableSoql.ConditionLogic logic;
		/** @description The condition logic, parsed once, which a merged query checks for each variant */
		private transient InvocableSoql.LogicNode logicTree;
		/** @description The queried object's describe, read once, which also checks its name */
		private transient DescribeSObjectResult objectDescribe;
		/** @description Expanded SELECT clauses by access level, since user mode omits fields the user can't read */
		private transient Map<System.AccessLevel, Set<String>> selectClausesByAccessLevel;
		/** @description The rendered query by access level, with `WHERE_PLACEHOLDER` for each variant's WHERE */
		private transient Map<System.AccessLevel, String> queryTemplatesByAccessLevel;

		/**
		 * @description Reads a condition's field from a record, following parent relationships
		 * @param record A record from this query
		 * @param index The condition's index
		 * @return The field's value, or null if a parent is blank
		 */
		private Object getFieldValue(SObject record, Integer index) {
			List<String> names = this.conditionPaths?.get(index);
			Integer lastIndex = names?.size() - 1;
			SObject parent = record;
			for (Integer position = 0; position < lastIndex; position++) {
				String relationshipName = names?.get(position);
				parent = parent?.getSObject(relationshipName);
			}
			String fieldName = names?.get(lastIndex);
			return parent?.get(fieldName);
		}

		/**
		 * @description The condition's operator, ex: EQUALS
		 * @param index The condition's index
		 * @return The operator's name
		 */
		private String getOperator(Integer index) {
			return this.conditions?.get(index)?.operator;
		}

		/**
		 * @description SOQL ignores case in text, except on case-sensitive fields, where only LIKE still ignores it
		 * @param index The condition's index
		 * @return Whether the condition compares text case-sensitively
		 */
		private Boolean isCaseSensitive(Integer index) {
			Boolean isCaseSensitiveField = this.conditionFields?.get(index)?.isCaseSensitive() == true;
			return isCaseSensitiveField && this.isPattern(index) == false;
		}

		/**
		 * @description Whether Apex can check the condition on a row as SOQL would
		 * @param index The condition's index
		 * @return Whether a merged query's split can check the condition
		 */
		private Boolean isCheckable(Integer index) {
			InvocableSoql.Condition condition = this.conditions?.get(index);
			// Date literals, Includes, and Excludes render in place, so a row has no value to check them against
			Boolean hasValue = condition?.isBound() == true || condition?.operator == InvocableSoql.NULL_CHECK;
			return hasValue && this.isKnownOperator(index) && this.isComparableType(index) && this.isSelectable(index);
		}

		/**
		 * @description Text ranges aren't known, since they follow SOQL's sort order, which Apex can't reproduce
		 * @param index The condition's index
		 * @return Whether Apex has a check for the condition's operator on its field's type
		 */
		private Boolean isKnownOperator(Integer index) {
			String operator = this.getOperator(index);
			Type valueType = this.getValueType(index);
			Boolean isRange =
				InvocableSoql.RANGE_OPERATORS?.contains(operator) && InvocableSoql.ORDERED_TYPES?.contains(valueType);
			return InvocableSoql.KEY_OPERATORS?.contains(operator) ||
				this.isPattern(index) ||
				operator == InvocableSoql.NULL_CHECK ||
				isRange;
		}

		/**
		 * @description Multi-select picklists compare sets of values
		 * SOQL converts currencies in a multi-currency org, which Apex can't
		 * @param index The condition's index
		 * @return Whether Apex compares the field's values as SOQL does
		 */
		private Boolean isComparableType(Integer index) {
			Schema.DisplayType fieldType = this.conditionFields?.get(index)?.getType();
			Boolean isMultiPicklist = fieldType == Schema.DisplayType.MULTIPICKLIST;
			Boolean isConvertedCurrency =
				fieldType == Schema.DisplayType.CURRENCY && UserInfo.isMultiCurrencyOrganization();
			return isMultiPicklist == false && isConvertedCurrency == false;
		}

		/**
		 * @description Only SOQL can match a LIKE pattern with wildcards in its middle
		 * A blank bound or pattern is checkable only when varying, since those are never under NOT
		 * @param index The condition's index
		 * @param value A variant's value for it
		 * @param isVarying Whether the condition's values differ between variants
		 * @return Whether a merged query's split can check the value
		 */
		private Boolean isCheckableValue(Integer index, Object value, Boolean isVarying) {
			String operator = this.getOperator(index);
			Boolean isRange = InvocableSoql.RANGE_OPERATORS?.contains(operator);
			Boolean isPattern = this.isPattern(index);
			String pattern = isPattern ? (String) value : null;
			Boolean isBlank = isPattern ? String.isEmpty(pattern) : value == null;
			Boolean isSimple = isPattern == false || new InvocableSoql.LikePattern(pattern)?.isSimple == true;
			// SOQL treats a blank range bound as true, and a blank pattern as Is Null, but both as false under NOT
			Boolean hasBlankBound = isBlank && (isRange || isPattern);
			return hasBlankBound ? isVarying : isSimple;
		}

		/**
		 * @description Contains, Starts With, Ends With, and Like bind a LIKE pattern; the rest bind values
		 * @param index The condition's index
		 * @return Whether the condition's value is a LIKE pattern
		 */
		private Boolean isPattern(Integer index) {
			return this.conditions?.get(index)?.isPattern() == true;
		}

		/**
		 * @description Resolves an interview's value for each condition, from its slot or the definition
		 * @param input The interview's input
		 * @return One value per condition: Is Null's true or false, else null for conditions that bind none
		 */
		@TestVisible
		private List<Object> resolveValues(InvocableSoql.Input input) {
			Map<String, Object> slotValues = input?.initSlotValues();
			List<Object> values = new List<Object>{};
			for (Integer index = 0; index < this.conditions?.size(); index++) {
				Object value = this.resolveValue(index, slotValues);
				values?.add(value);
			}
			return values;
		}

		/**
		 * @description Builds the query, binding every value, so values never become SOQL text
		 * @param values One value per condition, from `resolveValues`
		 * @param accessLevel The access level to query in
		 * @return The query, ready to run
		 */
		@TestVisible
		private Soql toSoql(List<Object> values, System.AccessLevel accessLevel) {
			InvocableSoql.Filter whereClause = new InvocableSoql.Filter(this, values, false);
			Map<String, Object> binds = this.initBinds(values);
			return (Soql) this.initSoql(whereClause, accessLevel)?.addBind(binds);
		}

		/**
		 * @description Builds a merged query, without OFFSET, which `page` applies to each interview's rows
		 * Leaves out the conditions the split applies alone; the caller sets its LIMIT
		 * @param values One value per condition, each varying one widened to cover every interview's
		 * @param omitted The indexes of the conditions the split applies
		 * @param accessLevel The access level to query in
		 * @return The query, ready to run
		 */
		private Soql toMergedSoql(List<Object> values, Set<Integer> omitted, System.AccessLevel accessLevel) {
			InvocableSoql.Filter whereClause = new InvocableSoql.Filter(this, values, false);
			whereClause.omitted = omitted;
			Map<String, Object> binds = this.initBinds(values);
			this.removeBinds(binds, omitted);
			Soql builder = this.initSoql(whereClause, accessLevel);
			return (Soql) builder?.setRowOffset(null)?.addBind(binds);
		}

		/**
		 * @description Applies OFFSET and LIMIT to one interview's rows from a merged query, which keeps query order
		 * @param rows The interview's rows
		 * @return The rows OFFSET and LIMIT keep
		 */
		private List<SObject> page(List<SObject> rows) {
			Integer startPosition = this.rowOffset ?? 0;
			Integer rowCount = rows?.size();
			Integer endPosition = Math.min(rowCount, startPosition + (this.rowLimit ?? rowCount));
			List<SObject> keptRows = new List<SObject>{};
			for (Integer position = startPosition; position < endPosition; position++) {
				SObject row = rows?.get(position);
				keptRows?.add(row);
			}
			return keptRows;
		}

		/**
		 * @description Renders the query with values in place of binds, for Flow's debug panel
		 * Renders only WHERE per variant, since all-field clauses for 200 variants exceed the CPU limit
		 * @param values One value per condition, from `resolveValues`
		 * @param accessLevel The access level to query in, which decides the fields that all-field selections include
		 * @return The query, with values filled in
		 */
		@TestVisible
		private String toQueryString(List<Object> values, System.AccessLevel accessLevel) {
			String template = this.getQueryTemplate(accessLevel);
			String whereClause = new InvocableSoql.Filter(this, values, true)?.toString();
			return template?.replace(InvocableSoql.WHERE_PLACEHOLDER, whereClause);
		}

		/**
		 * @description Renders the query once per access level, with a placeholder for the WHERE clause
		 * @param accessLevel The access level to query in
		 * @return The query, with `WHERE_PLACEHOLDER` as its WHERE clause, or none when there are no conditions
		 */
		private String getQueryTemplate(System.AccessLevel accessLevel) {
			String template = this.queryTemplatesByAccessLevel?.get(accessLevel) ?? this.renderTemplate(accessLevel);
			this.queryTemplatesByAccessLevel?.put(accessLevel, template);
			return template;
		}

		/**
		 * @description Renders the query with a placeholder for the WHERE clause
		 * @param accessLevel The access level to query in
		 * @return The query, with `WHERE_PLACEHOLDER` as its WHERE clause, or none when there are no conditions
		 */
		private String renderTemplate(System.AccessLevel accessLevel) {
			InvocableSoql.Placeholder whereClause = new InvocableSoql.Placeholder();
			return this.initSoql(whereClause, accessLevel)?.toString();
		}

		/**
		 * @description Adds each ORDER BY field
		 * @param builder The query being built
		 */
		private void addOrderBy(Soql builder) {
			for (InvocableSoql.SortOrder sortOrder : this.orderBy ?? new List<InvocableSoql.SortOrder>{}) {
				Soql.SortOrder order = sortOrder?.toSortOrder();
				builder?.addOrderBy(order);
			}
		}

		/**
		 * @description Adds the SELECT clauses, expanded once per access level, since a batch builds one per variant
		 * Each all-field selection describes every field of its object
		 * @param builder The query being built
		 */
		private void addSelect(Soql builder) {
			System.AccessLevel accessLevel = builder?.accessLevel;
			Set<String> cachedClauses = this.selectClausesByAccessLevel?.get(accessLevel);
			if (cachedClauses == null) {
				this.addFields(builder);
				// A copy, since the builder's set is live
				Set<String> clauses = builder?.selectClauses?.clone();
				this.selectClausesByAccessLevel?.put(accessLevel, clauses);
			} else {
				this.addClauses(builder, cachedClauses);
			}
		}

		/**
		 * @description Adds SELECT clauses as text
		 * @param builder The query being built
		 * @param clauses The clauses, already expanded
		 */
		private void addClauses(Soql builder, Set<String> clauses) {
			for (String clause : clauses) {
				builder?.addSelect(clause);
			}
		}

		/**
		 * @description Adds each field to SELECT, see `getSelectedFields`
		 * @param builder The query being built
		 */
		private void addFields(Soql builder) {
			List<String> fieldNames = this.getSelectedFields();
			for (String fieldName : fieldNames) {
				this.addField(builder, fieldName);
			}
		}

		/**
		 * @description The fields to select, plus each condition's field the object accepts in SELECT
		 * Selecting condition fields lets the split check merged rows against them
		 * @return The field names, ex: "Account.Owner.Name"
		 */
		private List<String> getSelectedFields() {
			List<String> selectedFields = this.fields ?? new List<String>{};
			List<String> fieldNames = new List<String>(selectedFields);
			for (Integer index = 0; index < this.conditions?.size(); index++) {
				this.addConditionField(fieldNames, index);
			}
			return fieldNames;
		}

		/**
		 * @description Adds a condition's field, unless the object rejects it in SELECT
		 * @param fieldNames The field names so far, which receive this one
		 * @param index The condition's index
		 */
		private void addConditionField(List<String> fieldNames, Integer index) {
			if (this.isSelectable(index)) {
				String fieldName = this.conditions?.get(index)?.field;
				fieldNames?.add(fieldName);
			}
		}

		/**
		 * @description Adds a field to SELECT, or every field of its object for a path ending in `*`
		 * @param builder The query being built
		 * @param fieldName A field path, ex: "Account.Name", or "Account.*" for every field of the account
		 */
		private void addField(Soql builder, String fieldName) {
			Boolean isAllFields = fieldName?.endsWith(InvocableSoql.ALL_FIELDS) == true;
			String relationshipPath = isAllFields ? this.toRelationshipPath(fieldName) : null;
			if (isAllFields == false) {
				builder?.addSelect(fieldName);
			} else if (String.isBlank(relationshipPath)) {
				builder?.selectAll();
			} else {
				builder?.selectAll(relationshipPath);
			}
		}

		/**
		 * @description Adds the WHERE clause, unless there are no conditions
		 * A blank one would leave a dangling AND before any condition a SOQL plugin adds
		 * @param builder The query being built
		 * @param whereClause The WHERE clause, with binds or values
		 */
		private void addWhere(Soql builder, Soql.Criteria whereClause) {
			if (this.conditions?.isEmpty() == false) {
				builder?.addWhere(whereClause);
			}
		}

		/**
		 * @description Describes the object and each condition's field once, checking every name and operator
		 * @return This query
		 * @throws System.IllegalArgumentException When the definition names an unknown field or operator
		 */
		private InvocableSoql.Query describe() {
			this.conditions = this.conditions ?? new List<InvocableSoql.Condition>{};
			this.objectDescribe = this.describeObject();
			this.initCaches();
			this.describeConditions();
			this.describeOtherFields();
			this.validatePaging();
			this.logic = this.initLogic();
			this.logicTree = new InvocableSoql.LogicParser(this.logic)?.parse();
			return this;
		}

		/** @description Starts the transient caches empty, since JSON deserialization skips constructors */
		private void initCaches() {
			this.selectClausesByAccessLevel = new Map<System.AccessLevel, Set<String>>{};
			this.queryTemplatesByAccessLevel = new Map<System.AccessLevel, String>{};
			this.conditionFields = new List<DescribeFieldResult>{};
			this.conditionPaths = new List<List<String>>{};
		}

		/**
		 * @description Checks each condition, and records its field and path for coercing and splitting
		 * @throws System.IllegalArgumentException When a condition names an unknown field or operator
		 */
		private void describeConditions() {
			for (InvocableSoql.Condition condition : this.conditions) {
				this.describeCondition(condition);
			}
		}

		/**
		 * @description Checks a condition, and records its field and path
		 * @param condition A condition from the definition
		 * @throws System.IllegalArgumentException When the condition names an unknown field or operator
		 */
		private void describeCondition(InvocableSoql.Condition condition) {
			condition?.validate();
			DescribeFieldResult fieldDescribe = this.describeField(condition?.field);
			this.conditionFields?.add(fieldDescribe);
			List<String> path = condition?.field?.split('\\.');
			this.conditionPaths?.add(path);
		}

		/**
		 * @description Checks the selected and sorted fields, like the condition fields, since each becomes SOQL text
		 * @throws System.IllegalArgumentException When a field doesn't exist
		 */
		private void describeOtherFields() {
			List<String> paths = this.listOtherPaths();
			for (String path : paths) {
				this.describePath(path);
			}
		}

		/**
		 * @description Lists the selected and sorted field paths
		 * @return The paths, ex: "Account.Name" or "Account.*"
		 */
		private List<String> listOtherPaths() {
			List<String> selectedFields = this.fields ?? new List<String>{};
			List<String> paths = new List<String>(selectedFields);
			for (InvocableSoql.SortOrder sortOrder : this.orderBy ?? new List<InvocableSoql.SortOrder>{}) {
				paths?.add(sortOrder?.field);
			}
			return paths;
		}

		/**
		 * @description Checks LIMIT and OFFSET as SOQL would, since a merged query leaves them out
		 * Without this, a definition that SOQL would reject alone could still run merged
		 * @throws System.IllegalArgumentException When LIMIT or OFFSET is out of range, or FOR UPDATE has an offset
		 */
		private void validatePaging() {
			Integer offset = this.rowOffset ?? 0;
			if ((this.rowLimit ?? 0) < 0) {
				IllegalArgumentException error = new IllegalArgumentException('Invalid limit: ' + this.rowLimit);
				throw error;
			} else if (offset < 0 || offset > InvocableSoql.MAX_OFFSET) {
				String message = 'Invalid offset, outside 0 to 2,000: ' + this.rowOffset;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			} else if (this.usage == 'FOR_UPDATE' && this.rowOffset != null) {
				IllegalArgumentException error = new IllegalArgumentException(
					'FOR UPDATE cannot be used with an offset'
				);
				throw error;
			}
		}

		/**
		 * @description Checks a selected or sorted path: its lookups for a path ending in `*`, or else its field
		 * @param path A field path, ex: "Account.Name" or "Account.*"
		 * @throws System.IllegalArgumentException When a relationship or field doesn't exist
		 */
		private void describePath(String path) {
			if (path?.endsWith(InvocableSoql.ALL_FIELDS) == true) {
				String relationshipPath = this.toRelationshipPath(path);
				DatabaseLayer.Utils.Schema.findLookups(this.objectDescribe, relationshipPath);
			} else {
				this.describeField(path);
			}
		}

		/**
		 * @description Strips the `*` from a path, ex: "Account.Owner" for "Account.Owner.*"
		 * @param path A path ending in `*`
		 * @return The relationships to the path's object; blank for the queried object itself
		 */
		private String toRelationshipPath(String path) {
			return path?.removeEnd(InvocableSoql.ALL_FIELDS)?.removeEnd('.');
		}

		/**
		 * @description Follows a field path's relationships to its field
		 * @param path A field API name, ex: "Account.Owner.Name"
		 * @return The field's describe
		 * @throws System.IllegalArgumentException When a relationship or field doesn't exist
		 */
		private DescribeFieldResult describeField(String path) {
			List<String> names = path?.split('\\.') ?? new List<String>{ null };
			Integer lastIndex = names?.size() - 1;
			String fieldName = names?.remove(lastIndex);
			String relationshipPath = String.join(names, '.');
			DescribeSObjectResult parentDescribe = this.describePathObject(relationshipPath);
			SObjectField field = parentDescribe?.fields?.getMap()?.get(fieldName);
			if (field != null) {
				return field?.getDescribe();
			} else {
				String message = 'Invalid field for ' + this.objectApiName + ': ' + path;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description Describes the object at the end of a relationship path
		 * @param relationshipPath Relationship names joined by dots
		 * @return The object's describe; the queried object's for a blank path
		 * @throws System.IllegalArgumentException When a relationship doesn't exist
		 */
		private DescribeSObjectResult describePathObject(String relationshipPath) {
			List<SObjectField> lookups = DatabaseLayer.Utils.Schema.findLookups(this.objectDescribe, relationshipPath);
			Integer lastIndex = lookups?.size() - 1;
			SObjectField lookup = (lastIndex >= 0) ? lookups?.get(lastIndex) : null;
			return (lookup != null) ? DatabaseLayer.Utils.Schema.describeParent(lookup) : this.objectDescribe;
		}

		// shortcut: UserRecordAccess takes 200 IDs per RecordId IN, which a merged query passes once its interviews
		// hold more distinct record IDs, ex: from IN collections or a platform event batch; chunk it if reported
		/**
		 * @description Whether the object accepts the condition's field in SELECT, to split merged rows by it
		 * UserRecordAccess rejects UserId; Soql leaves out its default Id, and SOQL rejects Id in its WHERE
		 * @param index The condition's index
		 * @return False for UserId on UserRecordAccess
		 */
		private Boolean isSelectable(Integer index) {
			SObjectField field = this.conditionFields?.get(index)?.getSObjectField();
			return field != UserRecordAccess.UserId;
		}

		/**
		 * @description Validated by `DatabaseLayerUtils.Schema.describeObject`, which throws for an unknown object
		 * @return The object's describe
		 * @throws System.IllegalArgumentException When the object is blank
		 */
		private DescribeSObjectResult describeObject() {
			if (String.isNotBlank(this.objectApiName)) {
				return DatabaseLayer.Utils.Schema.describeObject(this.objectApiName);
			} else {
				IllegalArgumentException error = new IllegalArgumentException('Missing object');
				throw error;
			}
		}

		/**
		 * @description Contains, Starts With, and Ends With match text literally, so `%` and `_` are escaped first
		 * Empty text binds null, like an unset resource, so it matches blank fields, not every value
		 * @param index The condition's index
		 * @param value The coerced value
		 * @return The LIKE pattern, or the value for other operators
		 */
		private Object addWildcards(Integer index, Object value) {
			String operator = this.getOperator(index);
			Boolean isLeading = operator == 'CONTAINS' || operator == 'ENDS_WITH';
			Boolean isTrailing = operator == 'CONTAINS' || operator == 'STARTS_WITH';
			Boolean isPattern = (isLeading || isTrailing) && value instanceof String;
			String text = isPattern ? this.escapeWildcards((String) value) : null;
			String prefix = isLeading ? '%' : '';
			String suffix = isTrailing ? '%' : '';
			String pattern = String.isEmpty(text) ? null : prefix + text + suffix;
			return isPattern ? pattern : value;
		}

		/**
		 * @description Escapes LIKE's escape character and wildcards, so the text matches literally
		 * @param text Text to match
		 * @return The text, with `\`, `%`, and `_` escaped
		 */
		private String escapeWildcards(String text) {
			return text?.replace('\\', '\\\\')?.replace('%', '\\%')?.replace('_', '\\_');
		}

		/**
		 * @description Unset collections bind as empty, since SOQL can't bind null to IN
		 * @param index The condition's index
		 * @param value The interview's value: a record collection binds as its records' IDs
		 * @return The value, ready to bind
		 */
		private Object prepareValue(Integer index, Object value) {
			String operator = this.getOperator(index);
			Boolean isCollection = InvocableSoql.COLLECTION_OPERATORS?.contains(operator);
			Object collection = isCollection ? (value ?? new List<Object>{}) : value;
			Boolean isRecords = collection instanceof List<SObject>;
			Object recordIds = isRecords ? this.getRecordIds((List<SObject>) collection) : null;
			Type valueType = this.getValueType(index);
			InvocableSoql.ValueCoercer coercer = new InvocableSoql.ValueCoercer(valueType);
			// Record IDs are already 18-character IDs, and converting each costs about 100 times as much as binding it
			Object coercedValue = recordIds ?? coercer?.coerce(collection);
			return this.addWildcards(index, coercedValue);
		}

		/**
		 * @description Binds a Record Collection slot by its records' IDs; duplicates collapse, as IN ignores them
		 * A record with no ID throws, since it can't match anything and usually means an unsaved record
		 * @param records The collection from a Record Collection slot
		 * @return The records' IDs, as a list, which binds without converting each ID
		 * @throws System.IllegalArgumentException When a record has no ID
		 */
		private List<Id> getRecordIds(List<SObject> records) {
			Map<Id, SObject> recordsById = new Map<Id, SObject>{};
			recordsById?.putAll(records);
			// After putAll from a typed list, ex: List<Account>, containsKey(null) misses null; keySet() finds it
			if (recordsById?.keySet()?.contains(null) == true) {
				String message = 'Record Collection contains a record with no ID';
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			} else {
				return new List<Id>(recordsById?.keySet());
			}
		}

		/**
		 * @description AND and OR join every condition; anything else is custom logic
		 * @return The logic, by condition number, ex: "1 AND 2"
		 * @throws System.IllegalArgumentException When custom logic is malformed, or skips or adds a condition
		 */
		private InvocableSoql.ConditionLogic initLogic() {
			String logic = this.getLogicName();
			Integer conditionCount = this.conditions?.size();
			List<Integer> numbers = InvocableSoql.listConditionNumbers(conditionCount);
			Boolean isPreset = logic == 'AND' || logic == 'OR';
			String expanded = isPreset ? String.join(numbers, ' ' + logic + ' ') : logic;
			InvocableSoql.ConditionLogic conditionLogic = new InvocableSoql.ConditionLogic(expanded);
			if (isPreset || conditionLogic?.isValid(conditionCount) == true) {
				return conditionLogic;
			} else {
				String message = 'Invalid condition logic: ' + this.conditionLogic;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description The condition logic, upper-cased; blank means AND
		 * @return AND, OR, or custom logic
		 */
		private String getLogicName() {
			String logic = this.conditionLogic?.trim()?.toUpperCase();
			return String.isBlank(logic) ? 'AND' : logic;
		}

		/**
		 * @description Fields of other types bind as text, ex: picklists
		 * @param index The condition's index
		 * @return The Apex type the condition's field binds as
		 */
		private Type getValueType(Integer index) {
			Schema.DisplayType fieldType = this.conditionFields?.get(index)?.getType();
			return InvocableSoql.VALUE_TYPES?.get(fieldType) ?? String.class;
		}

		/**
		 * @description Binds each condition's value by its index, ex: `:bind0`
		 * @param values One value per condition
		 * @return The binds
		 */
		private Map<String, Object> initBinds(List<Object> values) {
			Map<String, Object> binds = new Map<String, Object>{};
			for (Integer index = 0; index < this.conditions?.size(); index++) {
				this.addBind(binds, values, index);
			}
			return binds;
		}

		/**
		 * @description Binds a condition's value, unless it renders in place
		 * @param binds The binds so far, which receive this one
		 * @param values One value per condition
		 * @param index The condition's index
		 */
		private void addBind(Map<String, Object> binds, List<Object> values, Integer index) {
			if (this.conditions?.get(index)?.isBound() == true) {
				String bindName = InvocableSoql.BIND_PREFIX + index;
				Object value = values?.get(index);
				binds?.put(bindName, value);
			}
		}

		/**
		 * @description Drops the binds of conditions a merged query leaves out, since their criteria don't use them
		 * @param binds The binds
		 * @param omitted The indexes of the conditions the merged query leaves out
		 */
		private void removeBinds(Map<String, Object> binds, Set<Integer> omitted) {
			for (Integer index : omitted ?? InvocableSoql.NO_POSITIONS) {
				binds?.remove(InvocableSoql.BIND_PREFIX + index);
			}
		}

		/**
		 * @description Builds everything but the binds, shared by the query and its debug string
		 * @param whereClause The WHERE clause, with binds, or a placeholder for the debug string's values
		 * @param accessLevel The access level to query in
		 * @return The query
		 */
		private Soql initSoql(Soql.Criteria whereClause, System.AccessLevel accessLevel) {
			SObjectType objectType = this.objectDescribe?.getSObjectType();
			Soql builder = (Soql) DatabaseLayer.Soql?.newQuery(objectType)?.setAccessLevel(accessLevel);
			this.addSelect(builder);
			this.addWhere(builder, whereClause);
			this.addOrderBy(builder);
			Soql.Usage usageType = String.isBlank(this.usage) ? null : Soql.Usage.valueOf(this.usage);
			return (Soql) builder?.setRowLimit(this.rowLimit)?.setRowOffset(this.rowOffset)?.setUsage(usageType);
		}

		/**
		 * @description Conditions take their value from a slot, or else from the definition
		 * @param index The condition's index
		 * @param slotValues The interview's slot values, by name
		 * @return The value, ready to bind; Is Null's true or false; or null when the condition takes no value
		 */
		private Object resolveValue(Integer index, Map<String, Object> slotValues) {
			InvocableSoql.Condition condition = this.conditions?.get(index);
			Boolean isBound = condition?.isBound() == true;
			Boolean isNullCheck = condition?.operator == InvocableSoql.NULL_CHECK;
			Boolean hasSlot = (isBound || isNullCheck) && condition?.slot != null;
			Object value = hasSlot ? this.readSlot(slotValues, condition?.slot) : condition?.getStaticValue();
			Object boundValue = isBound ? this.prepareValue(index, value) : null;
			// Anything but false checks for null, including no value
			InvocableSoql.ValueCoercer booleanCoercer = new InvocableSoql.ValueCoercer(Boolean.class);
			return isNullCheck ? booleanCoercer?.coerce(value) != false : boundValue;
		}

		/**
		 * @description Reads a condition's slot
		 * @param slotValues The interview's slot values, by name
		 * @param name The slot's name, ex: "text1"
		 * @return The slot's value
		 * @throws System.IllegalArgumentException When no slot has that name
		 */
		private Object readSlot(Map<String, Object> slotValues, String name) {
			if (slotValues?.containsKey(name) == false) {
				IllegalArgumentException error = new IllegalArgumentException('Invalid slot: ' + name);
				throw error;
			} else {
				return slotValues?.get(name);
			}
		}
	}

	/** @description A filter on one field */
	public class Condition {
		/** @description A date literal, ex: "LAST_N_DAYS:30", used instead of a value */
		public String dateLiteral;
		/** @description The field API name, including parent fields, ex: "Account.Name" */
		public String field;
		/** @description A key of `OPERATOR_TOKENS`, ex: EQUALS */
		public String operator;
		/** @description The slot holding the value, ex: "text1", when it comes from a flow resource */
		public String slot;
		/** @description A static value, as text, when it doesn't come from a slot */
		public String value;
		/** @description Static values, for IN, NOT_IN, INCLUDES, and EXCLUDES */
		public List<String> values;

		/**
		 * @description Null checks, date literals, INCLUDES, and EXCLUDES are rendered in place; everything else binds
		 * @return Whether the condition binds a value
		 */
		private Boolean isBound() {
			Boolean isLiteral =
				InvocableSoql.LITERAL_OPERATORS?.contains(this.operator) == true ||
				this.operator == InvocableSoql.NULL_CHECK;
			return isLiteral == false && String.isBlank(this.dateLiteral);
		}

		/**
		 * @description Contains, Starts With, Ends With, and Like bind a LIKE pattern; the rest bind values
		 * @return Whether the condition's value is a LIKE pattern
		 */
		private Boolean isPattern() {
			return InvocableSoql.OPERATOR_TOKENS?.get(this.operator) == 'LIKE';
		}

		/**
		 * @description The definition holds collections in `values`, and anything else in `value`
		 * @return The static value or values
		 */
		private Object getStaticValue() {
			return this.values ?? (Object) this.value;
		}

		/**
		 * @description Renders the operand: a bind or value, a date literal, INCLUDES or EXCLUDES values, or null
		 * @param index The condition's index, which names its bind
		 * @param value The condition's value
		 * @param isLiteral Whether to render values in place of binds
		 * @return The operand
		 */
		private String renderOperand(Integer index, Object value, Boolean isLiteral) {
			// Values are only formatted for the debug string; the query binds them
			String operand;
			if (this.operator == InvocableSoql.NULL_CHECK) {
				operand = 'null';
			} else if (String.isNotBlank(this.dateLiteral)) {
				operand = this.dateLiteral;
			} else if (InvocableSoql.LITERAL_OPERATORS?.contains(this.operator) == true) {
				operand = new InvocableSoql.Literal(this.values)?.render();
			} else if (isLiteral == false) {
				operand = ':' + InvocableSoql.BIND_PREFIX + index;
			} else if (this.isPattern()) {
				operand = new InvocableSoql.Literal(value)?.renderPattern();
			} else {
				operand = new InvocableSoql.Literal(value)?.render();
			}
			return operand;
		}

		/**
		 * @description Renders the condition, ex: `Name = :bind0`
		 * @param index The condition's index, which names its bind
		 * @param value The condition's value
		 * @param isLiteral Whether to render values in place of binds
		 * @return The condition, as SOQL
		 */
		private String render(Integer index, Object value, Boolean isLiteral) {
			Boolean isNotNull = this.operator == InvocableSoql.NULL_CHECK && value == false;
			String tokenKey = isNotNull ? 'NOT_EQUALS' : this.operator;
			String token = InvocableSoql.OPERATOR_TOKENS?.get(tokenKey);
			String operand = this.renderOperand(index, value, isLiteral);
			return this.field + ' ' + token + ' ' + operand;
		}

		/**
		 * @description Checks the parts that become SOQL text: the operator and any date literal
		 * @throws System.IllegalArgumentException When the operator is unknown, or the date literal is malformed
		 */
		private void validate() {
			if (InvocableSoql.OPERATOR_TOKENS?.containsKey(this.operator) == false) {
				IllegalArgumentException error = new IllegalArgumentException('Invalid operator: ' + this.operator);
				throw error;
			} else if (this.dateLiteral != null && DatabaseLayer.Utils.isDateLiteral(this.dateLiteral) == false) {
				String message = 'Invalid date literal: ' + this.dateLiteral;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}
	}

	/** @description An ORDER BY field */
	public class SortOrder {
		/** @description ASCENDING (default) or DESCENDING */
		public String direction;
		/** @description The field API name, including parent fields */
		public String field;
		/** @description NULLS_FIRST or NULLS_LAST; blank is SOQL's default, NULLS_FIRST, which Get Records uses */
		public String nullOrder;

		/**
		 * @description Converts to the builder's sort order
		 * @return The sort order
		 */
		private Soql.SortOrder toSortOrder() {
			Soql.SortDirection sortDirection = Soql.SortDirection.valueOf(this.direction ?? 'ASCENDING');
			// The builder defaults to NULLS LAST, where SOQL and Get Records put blank values first
			String nullOrderName = String.isBlank(this.nullOrder) ? 'NULLS_FIRST' : this.nullOrder;
			Soql.NullOrder nullOrderType = Soql.NullOrder.valueOf(nullOrderName);
			Soql.SortOrder order = new Soql.SortOrder(this.field, sortDirection);
			return order?.setNullOrder(nullOrderType);
		}
	}

	/**
	 * @description A value as SOQL text, for the query string Flow's debug panel shows; queries bind values
	 * Dates format directly, not via a DateTime, which would shift them a day in time zones ahead of GMT
	 */
	private class Literal {
		/** @description The value, or collection of values, to render */
		private Object value;

		/**
		 * @description Holds the value to render
		 * @param value A value, or a collection of values
		 */
		private Literal(Object value) {
			this.value = value;
		}

		/**
		 * @description Renders the value as a SOQL literal
		 * @return The literal
		 */
		private String render() {
			String literal;
			if (this.value == null) {
				literal = 'null';
			} else if (this.value instanceof Iterable<Object>) {
				literal = this.renderList();
			} else if (this.value instanceof Date) {
				// Checked before DateTime, since a Date is also an instanceof DateTime
				literal = String.valueOf((Date) this.value);
			} else if (this.value instanceof DateTime) {
				literal = ((DateTime) this.value)?.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');
			} else if (this.value instanceof String) {
				literal = '\'' + String.escapeSingleQuotes((String) this.value) + '\'';
			} else {
				literal = String.valueOf(this.value);
			}
			return literal;
		}

		/**
		 * @description Escapes only quotes, since a LIKE pattern's backslashes are LIKE escapes, ex: `\%`
		 * @return The literal
		 */
		private String renderPattern() {
			String pattern = String.valueOf(this.value)?.replace('\'', '\\\'');
			return (this.value == null) ? 'null' : '\'' + pattern + '\'';
		}

		/**
		 * @description Renders a collection as a SOQL list, ex: `('a', 'b')`
		 * @return The list
		 */
		private String renderList() {
			List<String> literals = new List<String>{};
			for (Object element : (Iterable<Object>) this.value) {
				String literal = new InvocableSoql.Literal(element)?.render();
				literals?.add(literal);
			}
			return '(' + String.join(literals, ', ') + ')';
		}
	}

	/** @description Converts flow values and the editor's text to a field's type, since SOQL binds are typed */
	private class ValueCoercer {
		/** @description The field's Apex type, which a SOQL bind must match */
		private Type valueType;

		/**
		 * @description Holds the type to convert to
		 * @param valueType The field's Apex type
		 */
		private ValueCoercer(Type valueType) {
			this.valueType = valueType;
		}

		/**
		 * @description Converts a value, or each value in a collection
		 * @param value A value, or a collection of values
		 * @return The value as the field's type; a collection becomes a list of that type
		 */
		private Object coerce(Object value) {
			Boolean isCollection = value instanceof Iterable<Object>;
			return isCollection ? this.coerceList((Iterable<Object>) value) : this.coerceValue(value);
		}

		/**
		 * @description Coerces each value in a collection, since a list can't be converted to another element type
		 * Values a typed list takes as they are skip `coerceValue`, which costs 100 times as much each
		 * @param values The values
		 * @return A list of the field's type
		 */
		private List<Object> coerceList(Iterable<Object> values) {
			List<Object> coercedValues = this.initList();
			Boolean isNative = this.isNativeList(values);
			for (Object value : values) {
				Object element = isNative ? value : this.coerceValue(value);
				coercedValues?.add(element);
			}
			return coercedValues;
		}

		/**
		 * @description A blank stays null, since JSON can't read null as a date, date/time, or time
		 * @param value A single value
		 * @return The value as the field's type
		 */
		private Object coerceValue(Object value) {
			return (value == null) ? null : this.convertValue(value);
		}

		/**
		 * @description IDs convert directly; anything else goes through JSON
		 * @param value A single value, not blank
		 * @return The value as the field's type
		 * @throws System.IllegalArgumentException When a whole-number field gets a value with a fraction
		 */
		private Object convertValue(Object value) {
			this.checkWholeNumber(value);
			String text = String.valueOf(value);
			return (this.valueType == Id.class) ? this.coerceId(text) : this.deserializeValue(value);
		}

		/**
		 * @description Converts through JSON, which reads flow values and the editor's text alike
		 * @param value A single value, not an ID
		 * @return The value as the field's type
		 */
		private Object deserializeValue(Object value) {
			// JSON reads a zoneless time, ex: "10:30", in the user's time zone; Time fields hold the time as typed
			Boolean isLocalTime =
				value instanceof String &&
				this.valueType == Time.class &&
				((String) value).endsWith('Z') == false;
			Object zonedValue = isLocalTime ? value + 'Z' : value;
			String serialized = JSON.serialize(zonedValue);
			return JSON.deserialize(serialized, this.valueType);
		}

		/**
		 * @description Id.valueOf lengthens 15-character IDs, so they match the 18-character IDs that queries return
		 * A blank ID, ex: Flow's Blank Value, is null, since an empty string isn't an ID
		 * @param text The ID, 15 or 18 characters, or blank
		 * @return The 18-character ID, or null when blank
		 */
		private Id coerceId(String text) {
			return String.isBlank(text) ? null : Id.valueOf(text);
		}

		/**
		 * @description Fails a fraction for a whole-number field, which JSON would truncate, ex: `< 42.5` to `< 42`
		 * @param value A value for a condition
		 * @throws System.IllegalArgumentException When a whole-number field gets a value with a fraction
		 */
		private void checkWholeNumber(Object value) {
			Boolean isWholeType = this.valueType == Integer.class || this.valueType == Long.class;
			String text = String.valueOf(value);
			Decimal amount = (isWholeType && value != null) ? Decimal.valueOf(text) : null;
			if (amount?.round(System.RoundingMode.DOWN) != amount) {
				String message = 'Whole-number fields take no fractions: ' + value;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description Builds an empty list of a field's type, since SOQL can't bind a `List<Object>`
		 * @return The list
		 */
		private List<Object> initList() {
			String listTypeName = 'List<' + this.valueType?.getName() + '>';
			return (List<Object>) Type.forName(listTypeName)?.newInstance();
		}

		/**
		 * @description Text, numbers, dates, and date/times already of their field's type need no conversion
		 * IDs always convert, since a blank one is null
		 * @param values A collection of values
		 * @return True if the values can be added to the field's list as they are
		 */
		private Boolean isNativeList(Iterable<Object> values) {
			Boolean isText = this.valueType == String.class && values instanceof List<String>;
			Boolean isNumber = this.valueType == Decimal.class && values instanceof List<Decimal>;
			Boolean isDate = this.valueType == Date.class && values instanceof List<Date>;
			// A List<Date> is also an instance of List<DateTime>, so it's ruled out
			Boolean isDateTime =
				this.valueType == DateTime.class &&
				values instanceof List<DateTime> &&
				(values instanceof List<Date>) == false;
			return isText || isNumber || isDate || isDateTime;
		}
	}

	/** @description Renders as `WHERE_PLACEHOLDER`, so a rendered query can take each variant's WHERE clause */
	private class Placeholder implements Soql.Criteria {
		/**
		 * @description Renders the placeholder
		 * @return `WHERE_PLACEHOLDER`
		 */
		public override String toString() {
			return InvocableSoql.WHERE_PLACEHOLDER;
		}
	}

	/**
	 * @description The WHERE clause, rendered from the condition logic
	 * `Soql.ConditionalLogic` only joins with one of AND or OR, so custom logic needs its own criteria
	 */
	private class Filter implements Soql.Criteria {
		/** @description Whether to render values in place of binds, for the debug string */
		private Boolean isLiteral;
		/** @description Conditions a merged query leaves out, by index, for the split to apply */
		private Set<Integer> omitted;
		/** @description The query whose conditions render */
		private InvocableSoql.Query query;
		/** @description One value per condition, by index */
		private List<Object> values;

		/**
		 * @description Holds what rendering needs
		 * @param query The query
		 * @param values One value per condition
		 * @param isLiteral Whether to render values in place of binds
		 */
		private Filter(InvocableSoql.Query query, List<Object> values, Boolean isLiteral) {
			this.isLiteral = isLiteral;
			this.omitted = new Set<Integer>{};
			this.query = query;
			this.values = values;
		}

		/**
		 * @description Renders the logic, wrapping any top-level OR in parentheses
		 * @return The WHERE clause's criteria
		 */
		public override String toString() {
			InvocableSoql.ConditionLogic logic = this.query?.logic;
			String criteria = this.renderTokens(logic?.tokens);
			// Grouped, so a condition that a SOQL plugin adds with AND applies to all of it
			Boolean isGrouped = logic?.hasTopLevelOr();
			return isGrouped ? '(' + criteria + ')' : criteria;
		}

		/**
		 * @description Renders the logic token by token, replacing each condition number with its condition
		 * @param tokens The logic's tokens, in order
		 * @return The criteria, with each NOT and its operand in parentheses
		 */
		private String renderTokens(List<String> tokens) {
			InvocableSoql.CriteriaWriter writer = new InvocableSoql.CriteriaWriter();
			for (String token : tokens) {
				String renderedToken = this.renderToken(token);
				writer?.append(token, renderedToken);
			}
			return writer?.text;
		}

		/**
		 * @description Renders one token of the logic
		 * @param token A condition number, AND, OR, NOT, or a parenthesis
		 * @return The token as SOQL
		 */
		private String renderToken(String token) {
			// SOQL only allows NOT at the start of a group, ex: `A AND (NOT B)`
			String keyword = (token == 'NOT') ? '(NOT' : token;
			return token?.isNumeric() == true ? this.renderCondition(token) : keyword;
		}

		/**
		 * @description Renders a condition by its number in the logic
		 * A left-out condition renders as one every row passes, keeping the logic around it, ex: under OR
		 * @param conditionNumber The condition's number, starting at 1
		 * @return The condition, as SOQL
		 */
		private String renderCondition(String conditionNumber) {
			Integer index = Integer.valueOf(conditionNumber) - 1;
			Boolean isOmitted = this.omitted?.contains(index) == true;
			Object value = this.values?.get(index);
			return isOmitted ? 'Id != null' : this.query?.conditions?.get(index)?.render(index, value, this.isLiteral);
		}
	}

	/** @description Joins a WHERE clause's tokens, wrapping each NOT and its operand in parentheses */
	private class CriteriaWriter {
		/** @description The parenthesis depth after the last token */
		private Integer depth;
		/** @description The depth of each NOT still waiting for its operand to end, innermost last */
		private List<Integer> openNotDepths;
		/** @description The criteria so far */
		private String text;

		/** @description Starts with no criteria */
		private CriteriaWriter() {
			this.depth = 0;
			this.openNotDepths = new List<Integer>{};
			this.text = '';
		}

		/**
		 * @description Appends a token, then closes each NOT whose operand it ends, or opens one for a NOT
		 * @param token A condition number, AND, OR, NOT, or a parenthesis, from the logic
		 * @param renderedToken The token as SOQL
		 */
		private void append(String token, String renderedToken) {
			this.depth += InvocableSoql.getDepthChange(token);
			this.appendText(renderedToken);
			Boolean isOperandEnd = token == ')' || token?.isNumeric() == true;
			if (isOperandEnd) {
				this.closeNots();
			} else if (token == 'NOT') {
				this.openNotDepths?.add(this.depth);
			}
		}

		/** @description Closes each NOT whose operand just ended at this depth */
		private void closeNots() {
			Integer lastIndex = this.openNotDepths?.size() - 1;
			while (lastIndex >= 0 && this.openNotDepths?.get(lastIndex) == this.depth) {
				this.closeNot(lastIndex--);
			}
		}

		/**
		 * @description Closes a NOT's parentheses
		 * @param index The NOT's index in `openNotDepths`, its last
		 */
		private void closeNot(Integer index) {
			this.openNotDepths?.remove(index);
			this.appendText(')');
		}

		/**
		 * @description Joins tokens with spaces, except inside parentheses, ex: `(A OR B)`
		 * @param token The next token, as SOQL
		 */
		private void appendText(String token) {
			Boolean isTight = this.text == '' || this.text?.endsWith('(') == true || token == ')';
			String separator = isTight ? '' : ' ';
			this.text += separator + token;
		}
	}

	/**
	 * @description Runs a batch of interviews in as few queries as it can, since Flow sends a whole batch in one call
	 * Identical interviews share a query, and the rest a merged one; see `InvocableSoql.Splitter`
	 */
	private class Planner {
		/** @description Interviews that share a query definition and access level, by both */
		private Map<String, InvocableSoql.Batch> batches;

		/** @description Starts with no batches */
		private Planner() {
			this.batches = new Map<String, InvocableSoql.Batch>{};
		}

		/**
		 * @description Groups the interviews, runs each group's queries, then gives each interview its rows
		 * @param inputs One input per flow interview
		 * @return One output per input, in the same order
		 */
		private List<InvocableSoql.Output> run(List<InvocableSoql.Input> inputs) {
			List<InvocableSoql.Variant> variants = this.addInputs(inputs);
			this.runBatches();
			return this.initOutputs(variants);
		}

		/** @description Runs each batch's queries */
		private void runBatches() {
			for (InvocableSoql.Batch batch : this.batches?.values()) {
				batch?.run();
			}
		}

		/**
		 * @description Adds each interview to its batch
		 * @param inputs One input per flow interview
		 * @return Each interview's variant, in input order
		 */
		private List<InvocableSoql.Variant> addInputs(List<InvocableSoql.Input> inputs) {
			List<InvocableSoql.Variant> variants = new List<InvocableSoql.Variant>{};
			for (InvocableSoql.Input input : inputs) {
				InvocableSoql.Variant variant = this.addInput(input);
				variants?.add(variant);
			}
			return variants;
		}

		/**
		 * @description Gives each interview its variant's rows and query string
		 * @param variants Each interview's variant, in input order
		 * @return One output per interview, in the same order
		 */
		private List<InvocableSoql.Output> initOutputs(List<InvocableSoql.Variant> variants) {
			List<InvocableSoql.Output> outputs = new List<InvocableSoql.Output>{};
			for (InvocableSoql.Variant variant : variants) {
				InvocableSoql.Output output = new InvocableSoql.Output(variant?.records, variant?.queryString);
				outputs?.add(output);
			}
			return outputs;
		}

		/**
		 * @description Adds an interview to the batch for its query and access level
		 * @param input The interview's input
		 * @return The interview's distinct set of values, which receives its rows
		 */
		private InvocableSoql.Variant addInput(InvocableSoql.Input input) {
			System.AccessLevel accessLevel = DatabaseLayer.Utils.AccessLevels.parseOptedIn(
				input?.accessLevel,
				InvocableSoql.SYSTEM_MODE_PARAMETER
			);
			String levelName = DatabaseLayer.Utils.AccessLevels.getName(accessLevel);
			String key = levelName + ':' + input?.queryDefinition;
			InvocableSoql.Batch batch = this.batches?.get(key) ?? new InvocableSoql.Batch(input, accessLevel);
			this.batches?.put(key, batch);
			return batch?.addInput(input);
		}
	}

	/** @description Interviews with the same query and access level, which can share queries */
	private class Batch {
		/** @description The access level every interview in the batch queries in */
		private System.AccessLevel accessLevel;
		/** @description The query every interview in the batch shares, parsed once */
		private InvocableSoql.Query query;
		/** @description Each distinct set of values, by its JSON */
		private Map<String, InvocableSoql.Variant> variants;

		/**
		 * @description Parses the query once for every interview that shares it
		 * @param input The first interview's input
		 * @param accessLevel The interviews' access level
		 */
		private Batch(InvocableSoql.Input input, System.AccessLevel accessLevel) {
			this.accessLevel = accessLevel;
			this.query = input?.parseQuery();
			this.variants = new Map<String, InvocableSoql.Variant>{};
		}

		/**
		 * @description Interviews with the same values share a variant, and so a query
		 * @param input The interview's input
		 * @return The interview's variant
		 */
		private InvocableSoql.Variant addInput(InvocableSoql.Input input) {
			List<Object> values = this.query?.resolveValues(input);
			InvocableSoql.Variant candidate = new InvocableSoql.Variant(values);
			String key = String.join(candidate?.valueKeys, '\n');
			InvocableSoql.Variant variant = this.variants?.get(key) ?? candidate;
			this.variants?.put(key, variant);
			return variant;
		}

		/**
		 * @description Merges what it can into one query, and runs the rest one query each
		 * Renders each variant's query string once, for all its interviews
		 */
		private void run() {
			List<InvocableSoql.Variant> candidates = this.variants?.values();
			Boolean canMerge = candidates?.size() > 1;
			InvocableSoql.Splitter splitter = canMerge ? new InvocableSoql.Splitter(this.query, candidates) : null;
			if (splitter?.variants?.size() > 1) {
				this.runMerged(splitter);
			}
			for (InvocableSoql.Variant variant : candidates) {
				this.finishVariant(variant);
			}
		}

		/**
		 * @description Gives a variant its rows, from its own query when the merged one didn't serve it
		 * Also renders its query string
		 * @param variant The variant
		 */
		private void finishVariant(InvocableSoql.Variant variant) {
			variant.records = variant?.records ?? this.runAlone(variant);
			variant.queryString = this.query?.toQueryString(variant?.values, this.accessLevel);
		}

		/**
		 * @description Runs a variant's own query, for one the merged query didn't serve
		 * @param variant The variant
		 * @return Its rows
		 */
		private List<SObject> runAlone(InvocableSoql.Variant variant) {
			Soql builder = this.query?.toSoql(variant?.values, this.accessLevel);
			return this.runQuery(builder);
		}

		/**
		 * @description Runs one query for the splitter's variants, then splits its rows between them
		 * @param splitter The variants to merge, and how
		 */
		private void runMerged(InvocableSoql.Splitter splitter) {
			List<Object> values = splitter?.getMergedValues();
			Integer rowLimit = splitter?.getMergedLimit();
			Soql mergedQuery = this.query?.toMergedSoql(values, splitter?.droppedIndexes, this.accessLevel);
			mergedQuery?.setRowLimit(rowLimit);
			List<SObject> rows = this.runQuery(mergedQuery);
			splitter?.split(rows);
		}

		/**
		 * @description Runs SYSTEM_MODE without sharing, as Get Records does in system context, only if the org opts in
		 * Opt-in, since anyone with access to the class can call it via REST and choose what it reads
		 * @param builder The query
		 * @return The rows
		 */
		private List<SObject> runQuery(Soql builder) {
			Boolean isSystemMode = this.accessLevel == System.AccessLevel.SYSTEM_MODE;
			Boolean isWithoutSharing = isSystemMode && InvocableSoql.isSystemModeWithoutSharing();
			// Otherwise `Soql` inherits sharing from Flow, which calls the action with none, so it runs with sharing
			// USER_MODE enforces sharing itself
			return isWithoutSharing ? new InvocableSoql.SystemModeRunner()?.run(builder) : builder?.query();
		}
	}

	/**
	 * @description A simple LIKE pattern: text with an optional `%` at either end, ex: `abc%`
	 * Escaped wildcards, ex: `\%`, are text; any other makes it complex, which only SOQL can match
	 */
	@TestVisible
	private class LikePattern {
		/** @description Whether the pattern starts with a wildcard, ex: `%abc` */
		private Boolean isLeading;
		/** @description Whether Apex can match it, with no wildcards but at either end */
		private Boolean isSimple;
		/** @description Whether the pattern ends with a wildcard, ex: `abc%` */
		private Boolean isTrailing;
		/** @description The literal text, as a key, so each row is only compared, not normalized again */
		private String key;

		/**
		 * @description Parses the pattern
		 * @param pattern The pattern, as bound
		 */
		@TestVisible
		private LikePattern(String pattern) {
			this.parse(pattern);
		}

		/**
		 * @description Matches like SOQL would: a blank pattern, as `LIKE null` or `LIKE ''`, matches blank values
		 * @param candidate A field value's key, from a case-insensitive `ValueComparer.toKey`
		 * @return Whether the value matches
		 */
		@TestVisible
		private Boolean matches(String candidate) {
			Boolean isMatch;
			if (this.isLeading && this.isTrailing) {
				isMatch = candidate?.contains(this.key);
			} else if (this.isLeading) {
				isMatch = candidate?.endsWith(this.key);
			} else if (this.isTrailing) {
				isMatch = candidate?.startsWith(this.key);
			} else {
				isMatch = (candidate ?? '').equals(this.key);
			}
			return isMatch == true;
		}

		/**
		 * @description Reads the pattern's wildcards, and its literal text as a key
		 * @param pattern The pattern, as bound
		 */
		private void parse(String pattern) {
			this.isLeading = pattern?.startsWith('%') == true;
			String rest = this.isLeading ? pattern?.substring(1) : pattern;
			this.isTrailing = this.endsWithWildcard(rest);
			String body = this.isTrailing ? rest?.removeEnd('%') : rest;
			this.isSimple = this.isLiteralText(body);
			this.key = this.toKey(body);
		}

		/**
		 * @description Escaped backslashes go first, so `\\%` ends in a wildcard, and `\%` in a literal %
		 * @param rest The pattern, without its leading wildcard
		 * @return Whether it ends in an unescaped `%`
		 */
		private Boolean endsWithWildcard(String rest) {
			String withoutEscapedBackslashes = rest?.replace('\\\\', '');
			Boolean isEscaped = withoutEscapedBackslashes?.endsWith('\\%') == true;
			return withoutEscapedBackslashes?.endsWith('%') == true && isEscaped == false;
		}

		/**
		 * @description Whether the body has no wildcards, once its escapes are removed
		 * @param body The pattern, without its leading and trailing wildcards
		 * @return Whether Apex can match it
		 */
		private Boolean isLiteralText(String body) {
			String unescaped = body?.replace('\\\\', '')?.replace('\\%', '')?.replace('\\_', '');
			return unescaped?.containsAny('%_\\') == false;
		}

		/**
		 * @description Keys the literal text without case, as SOQL's LIKE ignores case, even on case-sensitive fields
		 * @param body The pattern, without its leading and trailing wildcards
		 * @return The key; '' for a blank pattern
		 */
		private String toKey(String body) {
			String text = this.unescape(body);
			return new InvocableSoql.ValueComparer(false)?.toKey(text) ?? '';
		}

		/**
		 * @description Resolves escapes, ex: `\%` to `%`
		 * Escaped backslashes are split out first, so `\\%` isn't read as an escaped wildcard
		 * @param body The pattern, without its leading and trailing wildcards
		 * @return The literal text
		 */
		private String unescape(String body) {
			List<String> pieces = new List<String>{};
			for (String piece : body?.split('\\\\\\\\', -1) ?? new List<String>{}) {
				String literal = piece?.replace('\\%', '%')?.replace('\\_', '_');
				pieces?.add(literal);
			}
			return String.join(pieces, '\\');
		}
	}

	/**
	 * @description Finds the simple patterns a value matches by looking up its prefixes, suffixes, and substrings
	 * Testing every pattern was too slow: 200 Contains values over 5,000 rows were a million tests
	 */
	@TestVisible
	private class LikePatternIndex {
		/** @description Patterns without wildcards, ex: `abc`, by key */
		private Map<String, Set<Integer>> exact;
		/** @description Patterns like `abc%`, by key, by key length */
		private Map<Integer, Map<String, Set<Integer>>> prefixes;
		/** @description Patterns like `%abc%`, by key, by key length */
		private Map<Integer, Map<String, Set<Integer>>> substrings;
		/** @description Each distinct `%abc%` key, to test a long value against when that's less work than lookups */
		private List<String> substringKeys;
		/** @description Patterns like `%abc`, by key, by key length */
		private Map<Integer, Map<String, Set<Integer>>> suffixes;

		/** @description Starts with no patterns */
		@TestVisible
		private LikePatternIndex() {
			this.exact = new Map<String, Set<Integer>>{};
			this.prefixes = new Map<Integer, Map<String, Set<Integer>>>{};
			this.substrings = new Map<Integer, Map<String, Set<Integer>>>{};
			this.substringKeys = new List<String>{};
			this.suffixes = new Map<Integer, Map<String, Set<Integer>>>{};
		}

		/**
		 * @description Adds a pattern
		 * @param pattern A simple pattern
		 * @param position The position its matches report
		 */
		@TestVisible
		private void add(InvocableSoql.LikePattern pattern, Integer position) {
			Map<String, Set<Integer>> positionsByKey = this.findPositionsByKey(pattern);
			Set<Integer> existing = positionsByKey?.get(pattern?.key);
			Boolean isNewSubstring = existing == null && pattern?.isLeading && pattern?.isTrailing;
			if (isNewSubstring) {
				this.substringKeys?.add(pattern?.key);
			}
			Set<Integer> positions = existing ?? new Set<Integer>{};
			positions?.add(position);
			positionsByKey?.put(pattern?.key, positions);
		}

		/**
		 * @description Lists the patterns a value matches
		 * An affix longer than the value is the whole value, so it can't equal a key that long
		 * @param key A field value's key, from `InvocableSoql.ValueComparer.toKey`
		 * @return The matching patterns' positions; only blank patterns for a null key, as SOQL matches `LIKE null`
		 */
		@TestVisible
		private Set<Integer> match(String key) {
			Set<Integer> positions = new Set<Integer>{};
			this.addMatches(positions, this.exact, key ?? '');
			if (key != null) {
				this.matchAffixes(positions, key, true);
				this.matchAffixes(positions, key, false);
				this.matchSubstrings(positions, key);
			}
			return positions;
		}

		/**
		 * @description Looks up the value's prefix, or suffix, of each pattern length
		 * @param positions The matches so far, which receive these
		 * @param key A field value's key
		 * @param isPrefix Whether to look up the value's start among prefixes, rather than its end among suffixes
		 */
		private void matchAffixes(Set<Integer> positions, String key, Boolean isPrefix) {
			Map<Integer, Map<String, Set<Integer>>> patternsByLength = isPrefix ? this.prefixes : this.suffixes;
			for (Integer length : patternsByLength?.keySet()) {
				String affix = isPrefix ? key?.left(length) : key?.right(length);
				this.addMatches(positions, patternsByLength?.get(length), affix);
			}
		}

		/**
		 * @description Picks the map a pattern belongs in, by its wildcards and key length
		 * @param pattern A simple pattern
		 * @return The map of its kind and length
		 */
		private Map<String, Set<Integer>> findPositionsByKey(InvocableSoql.LikePattern pattern) {
			Map<Integer, Map<String, Set<Integer>>> patternsByLength = this.findPatternsByLength(pattern);
			Integer length = pattern?.key?.length();
			Map<String, Set<Integer>> positionsByKey = patternsByLength?.get(length) ?? new Map<String, Set<Integer>>{};
			patternsByLength?.put(length, positionsByKey);
			return (patternsByLength == null) ? this.exact : positionsByKey;
		}

		/**
		 * @description Picks the patterns of a pattern's kind, by its wildcards
		 * @param pattern A simple pattern
		 * @return Those patterns by key length, or null for one without wildcards, which `exact` holds
		 */
		private Map<Integer, Map<String, Set<Integer>>> findPatternsByLength(InvocableSoql.LikePattern pattern) {
			Map<Integer, Map<String, Set<Integer>>> patternsByLength;
			if (pattern?.isLeading && pattern?.isTrailing) {
				patternsByLength = this.substrings;
			} else if (pattern?.isLeading) {
				patternsByLength = this.suffixes;
			} else if (pattern?.isTrailing) {
				patternsByLength = this.prefixes;
			} else {
				patternsByLength = null;
			}
			return patternsByLength;
		}

		/**
		 * @description Looks up each of the value's substrings of each pattern length
		 * Tests each pattern instead when that's less work, ex: a long value against a few patterns
		 * @param positions The matches so far, which receive these
		 * @param key A field value's key
		 */
		private void matchSubstrings(Set<Integer> positions, String key) {
			Integer lookupCount = this.countSubstringLookups(key);
			if (lookupCount <= this.substringKeys?.size()) {
				this.lookUpSubstrings(positions, key);
			} else {
				this.testSubstrings(positions, key);
			}
		}

		/**
		 * @description Counts the value's substrings of each pattern length, which is what looking them up costs
		 * @param key A field value's key
		 * @return The number of lookups
		 */
		private Integer countSubstringLookups(String key) {
			Integer keyLength = key?.length();
			Integer lookupCount = 0;
			for (Integer length : this.substrings?.keySet()) {
				lookupCount += Math.max(keyLength - length + 1, 0);
			}
			return lookupCount;
		}

		/**
		 * @description Looks up each of the value's substrings of each pattern length
		 * @param positions The matches so far, which receive these
		 * @param key A field value's key
		 */
		private void lookUpSubstrings(Set<Integer> positions, String key) {
			for (Integer length : this.substrings?.keySet()) {
				this.lookUpSubstringsOfLength(positions, key, length);
			}
		}

		/**
		 * @description Looks up each of the value's substrings of one pattern length
		 * @param positions The matches so far, which receive these
		 * @param key A field value's key
		 * @param length A `%abc%` key length
		 */
		private void lookUpSubstringsOfLength(Set<Integer> positions, String key, Integer length) {
			Map<String, Set<Integer>> positionsByKey = this.substrings?.get(length);
			for (Integer start = 0; start + length <= key?.length(); start++) {
				String substring = key?.substring(start, start + length);
				this.addMatches(positions, positionsByKey, substring);
			}
		}

		/**
		 * @description Tests the value against each `%abc%` pattern
		 * @param positions The matches so far, which receive these
		 * @param key A field value's key
		 */
		private void testSubstrings(Set<Integer> positions, String key) {
			for (String substring : this.substringKeys) {
				this.testSubstring(positions, key, substring);
			}
		}

		/**
		 * @description Tests the value against one `%abc%` pattern
		 * @param positions The matches so far, which receive this pattern's
		 * @param key A field value's key
		 * @param substring The pattern's key
		 */
		private void testSubstring(Set<Integer> positions, String key, String substring) {
			if (key?.contains(substring) == true) {
				Integer length = substring?.length();
				Map<String, Set<Integer>> positionsByKey = this.substrings?.get(length);
				this.addMatches(positions, positionsByKey, substring);
			}
		}

		/**
		 * @description Adds the positions of the patterns with a key
		 * @param positions The matches so far, which receive these
		 * @param positionsByKey Patterns by key
		 * @param key The key to look up
		 */
		private void addMatches(Set<Integer> positions, Map<String, Set<Integer>> positionsByKey, String key) {
			Set<Integer> matches = positionsByKey?.get(key) ?? InvocableSoql.NO_POSITIONS;
			positions?.addAll(matches);
		}
	}

	/** @description Runs queries without sharing, which `Soql` inherits, since it's `inherited sharing` */
	private without sharing class SystemModeRunner {
		/**
		 * @description Runs the query
		 * @param builder A SYSTEM_MODE query
		 * @return The rows
		 */
		private List<SObject> run(Soql builder) {
			return builder?.query();
		}
	}

	/**
	 * @description Merges variants into one query that matches any of their values, then splits its rows back to each
	 * Varying conditions widen; Apex checks each that does, and any a row could pass without, ex: under OR
	 */
	private class Splitter {
		/**
		 * @description Every merged variant's position, until it fills; the split stops when none are left
		 * Matches that hold every variant share this set
		 */
		private Set<Integer> allPositions;
		/** @description The rows each variant keeps, OFFSET plus LIMIT; null without a limit */
		private Integer capacity;
		/** @description Conditions Apex checks, by index: those not in a part of the logic the query guarantees */
		private Set<Integer> checkedIndexes;
		/** @description Conditions the merged query leaves out, ex: each interview's `Id != {!$Record.Id}` */
		private Set<Integer> droppedIndexes;
		/**
		 * @description Each condition's checker, listed once, since `Map.values()` builds a new list on each call
		 * Per row, that copy cost CPU in proportion to everything the checkers hold
		 */
		private List<InvocableSoql.ConditionMatcher> matchers;
		/** @description A checker for each condition Apex checks, by index */
		private Map<Integer, InvocableSoql.ConditionMatcher> matchersByIndex;
		/** @description The query every merged variant shares */
		private InvocableSoql.Query query;
		/** @description Conditions every row must pass, those joined to the rest only by AND, by index */
		private Set<Integer> requiredIndexes;
		/** @description Conditions in the logic whose values differ between variants, by index */
		private Set<Integer> varyingIndexes;
		/** @description The variants the merged query serves, by position; fewer than two when none can merge */
		private List<InvocableSoql.Variant> variants;

		/**
		 * @description Plans the merge: which variants it serves, and how Apex checks each condition
		 * @param query The query
		 * @param candidates Every variant in the batch
		 */
		private Splitter(InvocableSoql.Query query, List<InvocableSoql.Variant> candidates) {
			this.allPositions = new Set<Integer>{};
			this.checkedIndexes = new Set<Integer>{};
			this.droppedIndexes = new Set<Integer>{};
			this.matchers = new List<InvocableSoql.ConditionMatcher>{};
			this.matchersByIndex = new Map<Integer, InvocableSoql.ConditionMatcher>{};
			this.query = query;
			this.capacity = this.initCapacity();
			this.requiredIndexes = new Set<Integer>{};
			this.varyingIndexes = new Set<Integer>{};
			this.variants = new List<InvocableSoql.Variant>{};
			this.planMerge(candidates);
		}

		/**
		 * @description Counts the rows each variant keeps, since OFFSET skips rows that LIMIT then counts from
		 * @return OFFSET plus LIMIT, or null without a limit
		 */
		private Integer initCapacity() {
			return (this.query?.rowLimit == null) ? null : this.query?.rowLimit + (this.query?.rowOffset ?? 0);
		}

		/**
		 * @description Picks the variants the merge serves, then readies the split for them
		 * @param candidates Every variant in the batch
		 */
		private void planMerge(List<InvocableSoql.Variant> candidates) {
			List<InvocableSoql.Variant> mergeable = this.findMergeable(candidates);
			if (mergeable?.size() > 1) {
				this.variants = mergeable;
				this.initPositions();
				this.initMatchers();
				this.findDrivers(this.query?.logicTree);
			}
		}

		/**
		 * @description Plans the logic, then lists the variants whose values Apex can check
		 * @param candidates Every variant in the batch
		 * @return The variants that can merge; none when the logic can't
		 */
		private List<InvocableSoql.Variant> findMergeable(List<InvocableSoql.Variant> candidates) {
			InvocableSoql.LogicNode root = this.query?.logicTree;
			this.findVaryingIndexes(root, candidates);
			Boolean isMergeable = root != null && this.plan(root, true, false) && this.isLockable();
			this.findCheckedIndexes(root);
			return isMergeable ? this.findCheckable(candidates) : new List<InvocableSoql.Variant>{};
		}

		/**
		 * @description Limits the merged query when only exclusions by ID vary, since each ID excludes one row at most
		 * Each variant then finds its rows within its limit and offset, plus the IDs it excludes
		 * @return The limit, or null to read every row any variant could need
		 */
		private Integer getMergedLimit() {
			Integer mergedLimit = this.capacity;
			for (Integer index : this.varyingIndexes) {
				Integer excludedCount = this.matchersByIndex?.get(index)?.countMostExcluded();
				mergedLimit = (mergedLimit == null || excludedCount == null) ? null : mergedLimit + excludedCount;
			}
			return mergedLimit;
		}

		/**
		 * @description Whether merging keeps For Update's locks to the rows the interviews lock on their own
		 * Only a lone varying Equals or In does, without a limit, or with one for a required Equals on Id
		 * @return Whether the variants can merge, as far as locking goes
		 */
		private Boolean isLockable() {
			List<Integer> indexes = new List<Integer>(this.varyingIndexes);
			Boolean isLoneVarying = indexes?.size() == 1;
			InvocableSoql.Condition varying = isLoneVarying ? this.query?.conditions?.get(indexes?.get(0)) : null;
			Boolean isUnion = varying?.operator == 'EQUALS' || varying?.operator == 'IN';
			// Under OR, the rest of the logic can find rows past the ID's, which the merged query reads with no limit
			Boolean isRequired = this.requiredIndexes?.containsAll(this.varyingIndexes);
			Boolean isIdLookup = varying?.operator == 'EQUALS' && varying?.field == 'Id' && isRequired;
			// No offset to check: `validatePaging` already rejects one with For Update
			return this.query?.usage != 'FOR_UPDATE' || (isUnion && (this.capacity == null || isIdLookup));
		}

		/**
		 * @description Widens each varying condition, starting from the first variant's values
		 * The other conditions' values are the same for every variant
		 * @return One value per condition, ready to bind; left-out conditions keep a value they don't bind
		 */
		private List<Object> getMergedValues() {
			List<Object> values = this.variants?.get(0)?.values?.clone();
			for (Integer index : this.varyingIndexes) {
				Object mergedValue = this.getMergedValue(index);
				values?.set(index, mergedValue);
			}
			return values;
		}

		/**
		 * @description Widens a varying condition to every variant's values
		 * @param index The condition's index
		 * @return The widened value; null for a left-out condition, which binds nothing
		 */
		private Object getMergedValue(Integer index) {
			Boolean isDropped = this.droppedIndexes?.contains(index);
			return isDropped ? null : this.matchersByIndex?.get(index)?.getMergedValue();
		}

		/**
		 * @description Gives each variant the rows that pass its logic, in query order, then applies OFFSET and LIMIT
		 * With a limit, it stops once every variant has its rows, ex: for a limit of 1 over a whole table
		 * @param rows The merged query's rows
		 */
		private void split(List<SObject> rows) {
			this.clearRecords();
			this.addRows(rows);
			// Without an offset, the capacity already caps each variant at the limit
			if ((this.query?.rowOffset ?? 0) > 0) {
				this.pageVariants();
			}
		}

		/** @description Gives each variant an empty list of records, which marks it as served */
		private void clearRecords() {
			for (InvocableSoql.Variant variant : this.variants) {
				variant.records = new List<SObject>{};
			}
		}

		/**
		 * @description Adds each row, in query order, until every variant has the rows it keeps
		 * @param rows The merged query's rows
		 */
		private void addRows(List<SObject> rows) {
			Integer next = 0;
			while (this.capacity != 0 && this.allPositions?.isEmpty() == false && next < rows?.size()) {
				SObject row = rows?.get(next++);
				this.addRow(row);
			}
		}

		/** @description Applies OFFSET and LIMIT to each variant's rows */
		private void pageVariants() {
			for (InvocableSoql.Variant variant : this.variants) {
				variant.records = this.query?.page(variant?.records);
			}
		}

		/**
		 * @description Adds a row to each variant whose logic it passes
		 * @param row A row from the merged query
		 */
		private void addRow(SObject row) {
			this.prepareMatchers(row);
			List<Integer> filledPositions = this.addToMatches(row);
			// Closed after the row, since its matches can be the very sets that closing changes
			for (Integer position : filledPositions) {
				this.close(position);
			}
		}

		/**
		 * @description Has each checker read the row once, for every check of it
		 * @param row A row from the merged query
		 */
		private void prepareMatchers(SObject row) {
			for (InvocableSoql.ConditionMatcher matcher : this.matchers) {
				matcher?.prepare(row);
			}
		}

		/**
		 * @description Adds the row to each variant whose logic it passes
		 * @param row A row from the merged query, which the checkers have read
		 * @return The positions of the variants this row filled
		 */
		private List<Integer> addToMatches(SObject row) {
			List<Integer> filledPositions = new List<Integer>{};
			for (Integer position : this.matchNode(this.query?.logicTree)) {
				this.addToVariant(filledPositions, position, row);
			}
			return filledPositions;
		}

		/**
		 * @description Adds the row to a variant's records, noting the variant if the row filled it
		 * @param filledPositions The positions of the variants this row filled so far
		 * @param position The variant's position
		 * @param row A row the variant's logic passes
		 */
		private void addToVariant(List<Integer> filledPositions, Integer position, SObject row) {
			List<SObject> records = this.variants?.get(position)?.records;
			Boolean isFilled = this.addRecord(records, row);
			if (isFilled) {
				filledPositions?.add(position);
			}
		}

		/**
		 * @description Adds a row to a variant's records, unless it already has every row its limit keeps
		 * @param records The variant's records so far
		 * @param row A row the variant's logic passes
		 * @return Whether this row filled the variant
		 */
		private Boolean addRecord(List<SObject> records, SObject row) {
			Boolean isOpen = this.capacity == null || records?.size() < this.capacity;
			if (isOpen) {
				records?.add(row);
			}
			return isOpen && records?.size() == this.capacity;
		}

		/**
		 * @description Stops looking for rows for a variant that has every row its limit keeps
		 * Checkers that look through every variant for each row then skip it
		 * @param position The variant's position
		 */
		private void close(Integer position) {
			this.allPositions?.remove(position);
			for (InvocableSoql.ConditionMatcher matcher : this.matchers) {
				matcher?.close(position);
			}
		}

		/**
		 * @description Checks a part of the logic for one variant; a range on a blank field is unknown, as in SOQL
		 * A uniform part passes for every variant or none, so any position stands for all
		 * @param node A part of the logic
		 * @param position The variant's position
		 * @return True or false, or null when unknown
		 */
		private Boolean evaluate(InvocableSoql.LogicNode node, Integer position) {
			Boolean result;
			if (node?.isSkipped == true) {
				result = true;
			} else if (node?.index != null) {
				result = this.matchersByIndex?.get(node?.index)?.test(position);
			} else if (node?.operator == 'NOT') {
				InvocableSoql.LogicNode negated = node?.children?.get(0);
				Boolean value = this.evaluate(negated, position);
				result = (value == null) ? null : value == false;
			} else {
				result = this.evaluateJoined(node, position);
			}
			return result;
		}

		/**
		 * @description Joins an AND's or OR's parts in three-valued logic, where unknown is null
		 * An AND is false if any part is; an OR true if any is; otherwise either is unknown if any part is
		 * @param node An AND or OR
		 * @param position The variant's position
		 * @return True or false, or null when unknown
		 */
		private Boolean evaluateJoined(InvocableSoql.LogicNode node, Integer position) {
			Boolean isAnd = node?.operator == 'AND';
			Boolean result = isAnd;
			for (InvocableSoql.LogicNode child : node?.children) {
				Boolean value = this.evaluate(child, position);
				result = this.joinResult(result, value, isAnd);
			}
			return result;
		}

		/**
		 * @description Joins one more part's result into an AND's or OR's, in three-valued logic
		 * @param result The result of the parts so far
		 * @param value The next part's result
		 * @param isAnd Whether the parts join by AND, rather than OR
		 * @return True or false, or null when unknown
		 */
		private Boolean joinResult(Boolean result, Boolean value, Boolean isAnd) {
			Boolean isDecisive = value == (isAnd == false);
			Boolean isDecided = result == (isAnd == false);
			Boolean joined;
			if (isDecided || isDecisive) {
				joined = isAnd == false;
			} else if (value == null) {
				joined = null;
			} else {
				joined = result;
			}
			return joined;
		}

		/**
		 * @description Picks the part of each varying AND that rows are looked up by, once for every row
		 * Lists its other varying parts, which Apex checks only for the variants the lookup finds
		 * @param node A part of the logic
		 */
		private void findDrivers(InvocableSoql.LogicNode node) {
			Boolean isVaryingAnd = node?.operator == 'AND' && node?.isUniform == false;
			node.driver = isVaryingAnd ? this.findDriver(node) : null;
			node.others = isVaryingAnd ? this.listOthers(node) : new List<InvocableSoql.LogicNode>{};
			for (InvocableSoql.LogicNode child : node?.children) {
				this.findDrivers(child);
			}
		}

		/**
		 * @description Finds a part of an AND to look rows up by
		 * Prefers a condition whose lookup finds few variants, ex: Equals over Not Equals
		 * @param node An AND with varying conditions
		 * @return The varying part to look up
		 */
		private InvocableSoql.LogicNode findDriver(InvocableSoql.LogicNode node) {
			InvocableSoql.LogicNode driver;
			for (InvocableSoql.LogicNode child : node?.children) {
				driver = this.pickDriver(driver, child);
			}
			return driver;
		}

		/**
		 * @description Keeps the better of the driver so far and a part, if that part varies
		 * @param driver The driver so far, or null
		 * @param child A part of the AND
		 * @return The better driver
		 */
		private InvocableSoql.LogicNode pickDriver(InvocableSoql.LogicNode driver, InvocableSoql.LogicNode child) {
			Boolean isVarying = child?.isUniform == false;
			Boolean isBetter = driver == null || (this.isSelective(child) && this.isSelective(driver) == false);
			return (isVarying && isBetter) ? child : driver;
		}

		/**
		 * @description Lists an AND's varying parts besides its driver
		 * @param node An AND with varying conditions, whose driver is set
		 * @return The parts Apex checks for the variants its driver's lookup finds
		 */
		private List<InvocableSoql.LogicNode> listOthers(InvocableSoql.LogicNode node) {
			List<InvocableSoql.LogicNode> others = new List<InvocableSoql.LogicNode>{};
			for (InvocableSoql.LogicNode child : node?.children) {
				this.addOther(others, node, child);
			}
			return others;
		}

		/**
		 * @description Adds a part of an AND, unless it's the driver or uniform
		 * @param others The other parts so far, which receive this one
		 * @param node An AND with varying conditions, whose driver is set
		 * @param child A part of the AND
		 */
		private void addOther(
			List<InvocableSoql.LogicNode> others,
			InvocableSoql.LogicNode node,
			InvocableSoql.LogicNode child
		) {
			if (child != node?.driver && child?.isUniform == false) {
				others?.add(child);
			}
		}

		/**
		 * @description Records the varying conditions under a part of the logic
		 * @param node A part of the logic
		 * @param candidates Every variant in the batch
		 */
		private void findVaryingIndexes(InvocableSoql.LogicNode node, List<InvocableSoql.Variant> candidates) {
			if (node?.index != null && this.isVarying(node?.index, candidates)) {
				this.varyingIndexes?.add(node?.index);
			}
			for (InvocableSoql.LogicNode child : node?.children ?? new List<InvocableSoql.LogicNode>{}) {
				this.findVaryingIndexes(child, candidates);
			}
		}

		/**
		 * @description Records the conditions Apex checks: every one outside a part the query guarantees
		 * @param node A part of the logic
		 */
		private void findCheckedIndexes(InvocableSoql.LogicNode node) {
			Boolean isChecked = node?.isSkipped == false;
			if (node?.index != null && isChecked) {
				this.checkedIndexes?.add(node?.index);
			}
			for (InvocableSoql.LogicNode child : isChecked ? node?.children : new List<InvocableSoql.LogicNode>{}) {
				this.findCheckedIndexes(child);
			}
		}

		/**
		 * @description Lists the variants whose values Apex can check for every condition it checks
		 * @param candidates Every variant in the batch
		 * @return The variants that can merge
		 */
		private List<InvocableSoql.Variant> findCheckable(List<InvocableSoql.Variant> candidates) {
			List<InvocableSoql.Variant> checkableVariants = new List<InvocableSoql.Variant>{};
			for (InvocableSoql.Variant variant : candidates) {
				this.addCheckable(checkableVariants, variant);
			}
			return checkableVariants;
		}

		/**
		 * @description Adds a variant, if Apex can check its values
		 * @param checkableVariants The variants that can merge so far, which receive this one
		 * @param variant A variant in the batch
		 */
		private void addCheckable(List<InvocableSoql.Variant> checkableVariants, InvocableSoql.Variant variant) {
			if (this.hasCheckableValues(variant)) {
				checkableVariants?.add(variant);
			}
		}

		/**
		 * @description Whether Apex can check a variant's value for every condition it checks
		 * @param variant A variant in the batch
		 * @return Whether the variant can merge
		 */
		private Boolean hasCheckableValues(InvocableSoql.Variant variant) {
			Boolean isCheckable = true;
			for (Integer index : this.checkedIndexes) {
				Boolean isVarying = this.varyingIndexes?.contains(index);
				isCheckable &= this.query?.isCheckableValue(index, variant?.values?.get(index), isVarying);
			}
			return isCheckable;
		}

		/** @description Opens every merged variant, until it has the rows it keeps */
		private void initPositions() {
			for (Integer position = 0; position < this.variants?.size(); position++) {
				this.allPositions?.add(position);
			}
		}

		/** @description Builds a checker for each condition Apex checks, noting the varying ones the query drops */
		private void initMatchers() {
			for (Integer index : this.checkedIndexes) {
				this.addMatcher(index);
			}
		}

		/**
		 * @description Builds a condition's checker, noting the condition if it varies and the query drops it
		 * @param index The condition's index
		 */
		private void addMatcher(Integer index) {
			InvocableSoql.ConditionMatcher matcher = this.initMatcher(index);
			this.matchers?.add(matcher);
			this.matchersByIndex?.put(index, matcher);
			if (matcher?.isDropped == true && this.varyingIndexes?.contains(index) == true) {
				this.droppedIndexes?.add(index);
			}
		}

		/**
		 * @description Picks the checker for a condition's operator
		 * @param index The condition's index
		 * @return The checker
		 */
		private InvocableSoql.ConditionMatcher initMatcher(Integer index) {
			String operator = this.query?.getOperator(index);
			List<Object> values = this.listValues(index);
			InvocableSoql.ConditionMatcher matcher;
			if (operator == InvocableSoql.NULL_CHECK) {
				matcher = new InvocableSoql.NullCheckMatcher(this.query, index, values);
			} else if (InvocableSoql.RANGE_OPERATORS?.contains(operator) == true) {
				matcher = new InvocableSoql.RangeMatcher(this.query, index, values);
			} else if (this.query?.isPattern(index) == true) {
				matcher = new InvocableSoql.PatternMatcher(this.query, index, values);
			} else {
				matcher = new InvocableSoql.KeyMatcher(this.query, index, values);
			}
			return matcher;
		}

		/**
		 * @description Lists each merged variant's value for a condition
		 * @param index The condition's index
		 * @return The values, by position
		 */
		private List<Object> listValues(Integer index) {
			List<Object> values = new List<Object>{};
			for (InvocableSoql.Variant variant : this.variants) {
				Object value = variant?.values?.get(index);
				values?.add(value);
			}
			return values;
		}

		/**
		 * @description Whether a part of the logic is a condition whose lookup finds few variants
		 * @param node A part of the logic
		 * @return Whether looking it up narrows rows to a few variants
		 */
		private Boolean isSelective(InvocableSoql.LogicNode node) {
			return this.matchersByIndex?.get(node?.index)?.isSelective == true;
		}

		/**
		 * @description Whether variants hold different values for a condition
		 * @param index The condition's index
		 * @param candidates Every variant in the batch
		 * @return Whether its values differ
		 */
		private Boolean isVarying(Integer index, List<InvocableSoql.Variant> candidates) {
			Set<String> keys = new Set<String>{};
			for (InvocableSoql.Variant variant : candidates) {
				String key = variant?.valueKeys?.get(index);
				keys?.add(key);
			}
			return keys?.size() > 1;
		}

		/**
		 * @description Finds the variants whose logic the current row passes, by looking up its varying conditions
		 * @param node A part of the logic
		 * @return The positions of the variants it passes for; never changed by the caller
		 */
		private Set<Integer> matchNode(InvocableSoql.LogicNode node) {
			Set<Integer> matched;
			if (node?.isUniform == true) {
				matched = (this.evaluate(node, 0) == true) ? this.allPositions : InvocableSoql.NO_POSITIONS;
			} else if (node?.index != null) {
				matched = this.matchersByIndex?.get(node?.index)?.match();
			} else if (node?.operator == 'OR') {
				matched = this.matchAny(node);
			} else {
				matched = this.matchAll(node);
			}
			return matched;
		}

		/**
		 * @description An AND looks up one varying part, then checks the rest for just those variants
		 * @param node An AND with varying conditions
		 * @return The positions of the variants every part passes for
		 */
		private Set<Integer> matchAll(InvocableSoql.LogicNode node) {
			Boolean isUniformPassing = this.passesUniformParts(node);
			Set<Integer> candidates = isUniformPassing ? this.matchNode(node?.driver) : InvocableSoql.NO_POSITIONS;
			return (node?.others?.isEmpty() == true) ? candidates : this.testOthers(node, candidates);
		}

		/**
		 * @description Checks an AND's parts without varying conditions, which pass for every variant or none
		 * @param node An AND with varying conditions
		 * @return Whether every uniform part passes
		 */
		private Boolean passesUniformParts(InvocableSoql.LogicNode node) {
			Boolean isPassing = true;
			for (InvocableSoql.LogicNode child : node?.children) {
				isPassing &= child?.isUniform == false || this.evaluate(child, 0) == true;
			}
			return isPassing;
		}

		/**
		 * @description An OR unites its parts' matches
		 * @param node An OR with varying conditions
		 * @return The positions of the variants any part passes for
		 */
		private Set<Integer> matchAny(InvocableSoql.LogicNode node) {
			Set<Integer> matched = new Set<Integer>{};
			for (InvocableSoql.LogicNode child : node?.children) {
				Set<Integer> childMatches = this.matchNode(child);
				matched?.addAll(childMatches);
			}
			return matched;
		}

		/**
		 * @description Keeps the variants an AND's lookup found whose other varying parts pass too
		 * @param node An AND with varying conditions besides its driver
		 * @param candidates The variants its driver's lookup found
		 * @return The positions of the variants every part passes for
		 */
		private Set<Integer> testOthers(InvocableSoql.LogicNode node, Set<Integer> candidates) {
			Set<Integer> matched = new Set<Integer>{};
			for (Integer position : candidates) {
				this.addPassing(matched, node, position);
			}
			return matched;
		}

		/**
		 * @description Adds a variant, if an AND's other varying parts pass for it
		 * @param matched The positions of the variants every part passes for so far, which receive this one
		 * @param node An AND with varying conditions besides its driver
		 * @param position A position its driver's lookup found
		 */
		private void addPassing(Set<Integer> matched, InvocableSoql.LogicNode node, Integer position) {
			if (this.passesOthers(node, position)) {
				matched?.add(position);
			}
		}

		/**
		 * @description Checks an AND's varying parts, besides its driver, for one variant
		 * Varying conditions are never under NOT, so an unknown result fails like false
		 * @param node An AND with varying conditions besides its driver
		 * @param position The variant's position
		 * @return Whether every other varying part passes
		 */
		private Boolean passesOthers(InvocableSoql.LogicNode node, Integer position) {
			Boolean isPassing = true;
			for (InvocableSoql.LogicNode other : node?.others) {
				isPassing &= this.evaluate(other, position) == true;
			}
			return isPassing;
		}

		/**
		 * @description Marks the parts the query guarantees, those without varying conditions, and the required ones
		 * Then checks that Apex can check the rest
		 * @param node A part of the logic
		 * @param isRequired Whether every row must pass it, as for a part joined to the rest only by AND
		 * @param isNegated Whether it's under NOT
		 * @return Whether the variants can merge, as far as this part goes
		 */
		private Boolean plan(InvocableSoql.LogicNode node, Boolean isRequired, Boolean isNegated) {
			node.isUniform = this.varyingIndexes?.contains(node?.index) == false;
			Boolean isMergeable = this.planChildren(node, isRequired, isNegated);
			node.isSkipped = isRequired && node?.isUniform;
			if (isRequired && node?.index != null) {
				this.requiredIndexes?.add(node?.index);
			}
			Boolean isCheckable = this.isCheckableNode(node, isNegated);
			return node?.isSkipped || (isMergeable && isCheckable);
		}

		/**
		 * @description Plans each part of an AND, OR, or NOT; a part with varying conditions makes it vary too
		 * @param node A part of the logic
		 * @param isRequired Whether every row must pass it
		 * @param isNegated Whether it's under NOT
		 * @return Whether the variants can merge, as far as its parts go
		 */
		private Boolean planChildren(InvocableSoql.LogicNode node, Boolean isRequired, Boolean isNegated) {
			Boolean isChildRequired = isRequired && node?.operator == 'AND';
			Boolean isChildNegated = isNegated || node?.operator == 'NOT';
			Boolean isMergeable = true;
			for (InvocableSoql.LogicNode child : node?.children) {
				isMergeable &= this.plan(child, isChildRequired, isChildNegated);
			}
			node.isUniform &= this.areUniform(node?.children);
			return isMergeable;
		}

		/**
		 * @description Whether no part holds varying conditions, once each is planned
		 * @param children The parts of an AND, OR, or NOT
		 * @return Whether every part passes for every variant or none
		 */
		private Boolean areUniform(List<InvocableSoql.LogicNode> children) {
			Boolean isUniform = true;
			for (InvocableSoql.LogicNode child : children) {
				isUniform &= child?.isUniform;
			}
			return isUniform;
		}

		/**
		 * @description A varying condition widens, which NOT would turn into narrowing, so it can't be under NOT
		 * @param node A part of the logic
		 * @param isNegated Whether it's under NOT
		 * @return Whether Apex can check it: always for an AND, OR, or NOT, whose parts are checked on their own
		 */
		private Boolean isCheckableNode(InvocableSoql.LogicNode node, Boolean isNegated) {
			return node?.index == null ||
				(this.query?.isCheckable(node?.index) && (node?.isUniform || isNegated == false));
		}
	}

	/** @description Condition logic by number, ex: "1 AND (2 OR NOT 3)", split into its tokens once */
	private class ConditionLogic {
		/** @description The logic, which custom logic checks against `CUSTOM_LOGIC_PATTERN` */
		private String text;
		/** @description Numbers, AND, OR, NOT, and parentheses, upper-cased, in order */
		private List<String> tokens;

		/**
		 * @description Splits the logic into tokens
		 * @param text The logic, ex: "1 AND 2"
		 */
		private ConditionLogic(String text) {
			this.text = text ?? '';
			this.tokens = this.splitTokens();
		}

		/**
		 * @description Splits the logic into its tokens
		 * @return The tokens, upper-cased, in order
		 */
		private List<String> splitTokens() {
			List<String> tokens = new List<String>{};
			Matcher matcher = InvocableSoql.TOKEN_PATTERN.matcher(this.text);
			while (matcher?.find() == true) {
				String token = matcher?.group()?.toUpperCase();
				tokens?.add(token);
			}
			return tokens;
		}

		/**
		 * @description Custom logic holds only numbers, AND, OR, NOT, and parentheses, each where SOQL allows it
		 * @param conditionCount The number of conditions
		 * @return Whether the logic is valid custom logic
		 */
		private Boolean isValid(Integer conditionCount) {
			Boolean isAllowed = InvocableSoql.CUSTOM_LOGIC_PATTERN.matcher(this.text).matches();
			return isAllowed && this.isWellFormed() && this.namesConditions(conditionCount);
		}

		/**
		 * @description Whether the logic names every condition, and only those
		 * Like Get Records, a condition the logic leaves out fails, rather than silently not applying
		 * @param conditionCount The number of conditions
		 * @return True if the logic's numbers are exactly 1 to the number of conditions
		 */
		private Boolean namesConditions(Integer conditionCount) {
			Set<Integer> namedNumbers = this.findConditionNumbers();
			List<Integer> numbers = InvocableSoql.listConditionNumbers(conditionCount);
			Set<Integer> conditionNumbers = new Set<Integer>(numbers);
			return namedNumbers?.equals(conditionNumbers) == true;
		}

		/**
		 * @description Lists the condition numbers the logic names
		 * @return The numbers, ex: 1 and 2 for "1 AND (2 OR 1)"
		 */
		private Set<Integer> findConditionNumbers() {
			Set<Integer> namedNumbers = new Set<Integer>{};
			for (String token : this.tokens) {
				this.addConditionNumber(namedNumbers, token);
			}
			return namedNumbers;
		}

		/**
		 * @description Adds a token's condition number, if it's one
		 * @param namedNumbers The numbers so far, which receive this one
		 * @param token A condition number, AND, OR, NOT, or a parenthesis
		 */
		private void addConditionNumber(Set<Integer> namedNumbers, String token) {
			if (token?.isNumeric() == true) {
				Integer conditionNumber = Integer.valueOf(token);
				namedNumbers?.add(conditionNumber);
			}
		}

		/**
		 * @description Whether logic joins anything with OR outside parentheses, ex: `1 OR 2` but not `1 AND (2 OR 3)`
		 * @return True if any OR is outside parentheses
		 */
		private Boolean hasTopLevelOr() {
			Integer depth = 0;
			Boolean hasOr = false;
			for (String token : this.tokens) {
				depth += InvocableSoql.getDepthChange(token);
				hasOr = hasOr || (token == 'OR' && depth == 0);
			}
			return hasOr;
		}

		/**
		 * @description Checks custom logic's grammar: operands, ex: `1`, `NOT 1`, or `(1 OR 2)`, joined by AND or OR
		 * Otherwise SOQL fails every query, on a syntax error that doesn't name the logic
		 * @return True if the logic is well formed
		 */
		private Boolean isWellFormed() {
			return this.isAlternating() && this.isBalanced();
		}

		/**
		 * @description Whether operands and AND or OR alternate, starting and ending with an operand
		 * @return True if each token comes where SOQL allows it
		 */
		private Boolean isAlternating() {
			Boolean isOperandNext = true;
			Boolean isValid = true;
			for (String token : this.tokens) {
				isValid &= this.startsOperand(token) == isOperandNext;
				isOperandNext = token == 'AND' || token == 'OR' || token == 'NOT' || token == '(';
			}
			return isValid && isOperandNext == false;
		}

		/**
		 * @description Whether a token starts an operand: a condition number, NOT, or an opening parenthesis
		 * @param token A condition number, AND, OR, NOT, or a parenthesis
		 * @return True if the token starts an operand
		 */
		private Boolean startsOperand(String token) {
			return token == 'NOT' || token == '(' || token?.isNumeric() == true;
		}

		/**
		 * @description Whether every parenthesis closes one opened before it, and all of them close
		 * @return True if the parentheses balance
		 */
		private Boolean isBalanced() {
			Integer depth = 0;
			Boolean isNeverNegative = true;
			for (String token : this.tokens) {
				depth += InvocableSoql.getDepthChange(token);
				isNeverNegative &= depth >= 0;
			}
			return isNeverNegative && depth == 0;
		}
	}

	/** @description A part of the condition logic: a condition, or an AND, OR, or NOT of other parts */
	private class LogicNode {
		/** @description The parts an AND, OR, or NOT joins; empty for a condition */
		private List<InvocableSoql.LogicNode> children;
		/** @description For an AND with varying conditions, the part a merged query's rows are looked up by */
		private InvocableSoql.LogicNode driver;
		/** @description The condition's index, for a condition */
		private Integer index;
		/** @description Whether the merged query guarantees every row passes it, so Apex needn't check it */
		private Boolean isSkipped;
		/** @description Whether it holds no varying conditions, so it passes for every variant or none */
		private Boolean isUniform;
		/** @description AND, OR, or NOT; blank for a condition */
		private String operator;
		/** @description For an AND with varying conditions, the varying parts besides its driver */
		private List<InvocableSoql.LogicNode> others;

		/**
		 * @description Builds a part of the logic
		 * @param operator AND, OR, or NOT; blank for a condition
		 * @param index The condition's index, for a condition
		 */
		private LogicNode(String operator, Integer index) {
			this.children = new List<InvocableSoql.LogicNode>{};
			this.index = index;
			this.isSkipped = false;
			this.isUniform = true;
			this.operator = operator;
			this.others = new List<InvocableSoql.LogicNode>{};
		}
	}

	/**
	 * @description Parses condition logic into `InvocableSoql.LogicNode`s
	 * Rejects AND and OR side by side without parentheses, like SOQL, so precedence never matters
	 */
	private class LogicParser {
		/** @description The index of the next token to read */
		private Integer position;
		/** @description The logic, for the error message */
		private String text;
		/** @description The logic's tokens, in order */
		private List<String> tokens;

		/**
		 * @description Reads the logic's tokens
		 * @param logic Well-formed logic, by condition number, ex: "1 AND (2 OR NOT 3)"
		 */
		private LogicParser(InvocableSoql.ConditionLogic logic) {
			this.position = 0;
			this.text = logic?.text;
			this.tokens = logic?.tokens ?? new List<String>{};
		}

		/**
		 * @description Parses the logic
		 * @return Its root, or null for logic without conditions
		 */
		private InvocableSoql.LogicNode parse() {
			return this.tokens?.isEmpty() == true ? null : this.parseGroup();
		}

		/**
		 * @description Parses an operand, or operands joined by AND or OR
		 * @return The part
		 * @throws System.IllegalArgumentException When AND and OR join operands without parentheses, ex: `1 AND 2 OR 3`
		 */
		private InvocableSoql.LogicNode parseGroup() {
			InvocableSoql.LogicNode operand = this.parseOperand();
			return this.isJoinNext() ? this.parseJoined(operand) : operand;
		}

		/**
		 * @description Joins a run of operands with the same AND or OR into one part
		 * @param first The run's first operand
		 * @return The part
		 * @throws System.IllegalArgumentException When AND and OR join operands without parentheses, ex: `1 AND 2 OR 3`
		 */
		private InvocableSoql.LogicNode parseJoined(InvocableSoql.LogicNode first) {
			String operator = this.peek();
			InvocableSoql.LogicNode joined = new InvocableSoql.LogicNode(operator, null);
			joined?.children?.add(first);
			while (this.isJoinNext()) {
				this.addJoined(joined);
			}
			return joined;
		}

		/**
		 * @description Reads the next AND or OR and its operand into a run
		 * @param joined The run's part so far
		 * @throws System.IllegalArgumentException When the AND or OR differs from the run's
		 */
		private void addJoined(InvocableSoql.LogicNode joined) {
			String operator = this.next();
			InvocableSoql.LogicNode operand = this.parseOperand();
			this.validateOperator(joined, operator);
			joined?.children?.add(operand);
		}

		/**
		 * @description A run takes only its first AND or OR; mixing them needs parentheses
		 * @param joined The run's part so far
		 * @param operator The AND or OR that joins the next operand
		 * @throws System.IllegalArgumentException When the operator differs from the run's
		 */
		private void validateOperator(InvocableSoql.LogicNode joined, String operator) {
			if (operator != joined?.operator) {
				String message = 'Invalid condition logic: ' + this.text;
				IllegalArgumentException error = new IllegalArgumentException(message);
				throw error;
			}
		}

		/**
		 * @description Parses a condition number, NOT and its operand, or a parenthesized group
		 * @return The part
		 */
		private InvocableSoql.LogicNode parseOperand() {
			String token = this.next();
			InvocableSoql.LogicNode operand;
			if (token == 'NOT') {
				operand = new InvocableSoql.LogicNode(token, null);
				InvocableSoql.LogicNode negated = this.parseOperand();
				operand?.children?.add(negated);
			} else if (token == '(') {
				operand = this.parseGroup();
				// Skips the closing parenthesis
				this.next();
			} else {
				Integer index = Integer.valueOf(token) - 1;
				operand = new InvocableSoql.LogicNode(null, index);
			}
			return operand;
		}

		/**
		 * @description Whether AND or OR comes next
		 * @return True if the next token joins operands
		 */
		private Boolean isJoinNext() {
			String token = this.peek();
			return token == 'AND' || token == 'OR';
		}

		/**
		 * @description Reads the next token without moving past it
		 * @return The token, or null after the last
		 */
		private String peek() {
			return (this.position < this.tokens?.size()) ? this.tokens?.get(this.position) : null;
		}

		/**
		 * @description Reads the next token
		 * @return The token
		 */
		private String next() {
			return this.tokens?.get(this.position++);
		}
	}

	/** @description Reduces values to what Apex compares them by, the way SOQL compares them */
	@TestVisible
	private class ValueComparer {
		/** @description Whether text keeps its case, as on case-sensitive fields */
		private Boolean isCaseSensitive;

		/**
		 * @description Holds how text compares
		 * @param isCaseSensitive Whether the field compares text by case
		 */
		@TestVisible
		private ValueComparer(Boolean isCaseSensitive) {
			this.isCaseSensitive = isCaseSensitive;
		}

		/**
		 * @description Keys a value as SOQL compares it: decimals ignore scale, and text case, unless case-sensitive
		 * Lowercases by `en_US` rules, since the user's locale can lowercase a value and its row differently
		 * @param value A field value, or a value the field was compared to
		 * @return The value's key, or null for a null value
		 */
		@TestVisible
		private String toKey(Object value) {
			Boolean isDecimal = value instanceof Decimal;
			String text = isDecimal ? ((Decimal) value)?.stripTrailingZeros()?.toPlainString() : String.valueOf(value);
			// Fixed rules, since in Turkish `LIMITED` lowercases to `lımıted`; IDs are 18 characters, so still unique
			return (this.isCaseSensitive == true) ? text : text?.toLowerCase('en_US');
		}

		/**
		 * @description Converts a value to a number that orders like it, so ranges compare every ordered type alike
		 * @param value A number, date, date/time, or time
		 * @return The value's order, or null for a null value
		 */
		private Decimal toOrdinal(Object value) {
			Decimal ordinal;
			if (value instanceof Time) {
				ordinal = DateTime.newInstanceGmt(InvocableSoql.EPOCH, (Time) value)?.getTime();
			} else if (value instanceof Date) {
				// Checked before DateTime, since a Date is also an instanceof DateTime
				ordinal = InvocableSoql.EPOCH.daysBetween((Date) value);
			} else if (value instanceof DateTime) {
				// SOQL drops a bound's milliseconds, and stores none, so date/times compare whole seconds
				Decimal milliseconds = ((DateTime) value)?.getTime();
				ordinal = (milliseconds / 1000)?.round(System.RoundingMode.FLOOR);
			} else {
				ordinal = (Decimal) value;
			}
			return ordinal;
		}
	}

	/**
	 * @description Checks one condition on a merged query's rows, for each variant
	 * Holds no reference back to the splitter, so what it reaches doesn't grow as the split collects rows
	 */
	private abstract class ConditionMatcher {
		/** @description Keys and orders values as SOQL compares them on the condition's field */
		protected InvocableSoql.ValueComparer comparer;
		/** @description The condition's index, by which the query reads its operator and each row's value */
		protected Integer index;
		/** @description Whether the merged query leaves the condition out when its values vary */
		protected Boolean isDropped;
		/** @description Whether a lookup finds few variants, so an AND can check the rest for just those */
		protected Boolean isSelective;
		/** @description The variants still short of the rows they keep, by position */
		protected Set<Integer> openPositions;
		/** @description The query, which reads each row's value for the condition */
		protected InvocableSoql.Query query;
		/** @description The current row's value for the condition's field */
		protected Object rowValue;
		/** @description Each variant's value for the condition, by position */
		protected List<Object> values;

		/**
		 * @description Holds what checking needs
		 * @param query The query
		 * @param index The condition's index
		 * @param values Each variant's value for the condition, by position
		 */
		protected ConditionMatcher(InvocableSoql.Query query, Integer index, List<Object> values) {
			Boolean isCaseSensitive = query?.isCaseSensitive(index);
			this.comparer = new InvocableSoql.ValueComparer(isCaseSensitive);
			this.index = index;
			this.isDropped = false;
			this.isSelective = false;
			this.openPositions = new Set<Integer>{};
			this.query = query;
			this.values = values;
			this.openAllPositions();
		}

		/**
		 * @description Unions every variant's values into one list of the field's type, as SOQL binds are typed
		 * Equals and LIKE bind a list as they would a single value, ex: `Name = :list` matches any of them
		 * @return The merged value
		 */
		public virtual Object getMergedValue() {
			Type valueType = this.query?.getValueType(this.index);
			List<Object> merged = new InvocableSoql.ValueCoercer(valueType)?.initList();
			for (Object value : this.values) {
				List<Object> elements = this.toList(value);
				merged?.addAll(elements);
			}
			return merged;
		}

		/**
		 * @description The most rows the condition excludes for any variant, when that's known
		 * @return The count, or null when it can exclude any number of rows
		 */
		public virtual Integer countMostExcluded() {
			return null;
		}

		/**
		 * @description Stops matching a variant that has every row it keeps
		 * Only checkers that look through every variant drop it; lookups by key or pattern find few anyway
		 * @param position The variant's position
		 */
		public virtual void close(Integer position) {
			this.openPositions?.remove(position);
		}

		/**
		 * @description Reads the row's value for the condition's field, once for every check of the row
		 * @param row A row from the merged query
		 */
		public virtual void prepare(SObject row) {
			this.rowValue = this.query?.getFieldValue(row, this.index);
		}

		/**
		 * @description Finds the variants the current row passes the condition for
		 * @return Their positions; never changed by the caller
		 */
		public abstract Set<Integer> match();

		/**
		 * @description Checks the current row for one variant
		 * @param position The variant's position
		 * @return True or false, or null when unknown, ex: a range on a blank field
		 */
		public abstract Boolean test(Integer position);

		/**
		 * @description Treats a single value as a one-item list, so Equals and In values merge alike
		 * In values are already lists, returned as is, so callers only read the result
		 * @param value A value, or a list of values
		 * @return The values
		 */
		protected List<Object> toList(Object value) {
			Boolean isList = value instanceof List<Object>;
			return isList ? (List<Object>) value : new List<Object>{ value };
		}

		/** @description Opens every variant, until it has the rows it keeps */
		private void openAllPositions() {
			for (Integer position = 0; position < this.values?.size(); position++) {
				this.openPositions?.add(position);
			}
		}
	}

	/** @description Checks Equals, In, Not Equals, and Not In by key, so a row's key looks up its variants */
	private class KeyMatcher extends InvocableSoql.ConditionMatcher {
		/** @description Not Equals and Not In match the variants without the row's key */
		private Boolean isNegated;
		/** @description Each key's variants */
		private Map<String, Set<Integer>> positionsByKey;
		/** @description The variants with the current row's key, looked up once for every check of the row */
		private Set<Integer> rowPositions;

		/**
		 * @description Indexes each variant's values by key
		 * @param query The query
		 * @param index The condition's index
		 * @param values Each variant's value for the condition, by position
		 */
		private KeyMatcher(InvocableSoql.Query query, Integer index, List<Object> values) {
			super(query, index, values);
			String operator = query?.getOperator(index);
			this.isNegated = operator == 'NOT_EQUALS' || operator == 'NOT_IN';
			this.isDropped = this.isNegated;
			this.isSelective = this.isNegated == false;
			this.positionsByKey = new Map<String, Set<Integer>>{};
			this.addVariants();
		}

		/**
		 * @description Not Equals and Not In on Id exclude one row per ID at most, ex: `Id != {!$Record.Id}`
		 * @return The most IDs any variant excludes, or null for other conditions
		 */
		public override Integer countMostExcluded() {
			Boolean isIdField = this.query?.conditions?.get(this.index)?.field == 'Id';
			Integer mostExcluded = 0;
			for (Object value : this.values) {
				Integer excludedCount = this.toList(value)?.size();
				mostExcluded = Math.max(mostExcluded, excludedCount);
			}
			return (this.isNegated && isIdField) ? mostExcluded : null;
		}

		/**
		 * @description Finds the variants with the row's key, or for Not Equals and Not In, the other open ones
		 * @return Their positions
		 */
		public override Set<Integer> match() {
			return this.isNegated ? this.findOthers() : this.rowPositions;
		}

		/**
		 * @description Looks up the variants with the row's key
		 * @param row A row from the merged query
		 */
		public override void prepare(SObject row) {
			super.prepare(row);
			String rowKey = this.toKey(this.rowValue);
			this.rowPositions = this.positionsByKey?.get(rowKey) ?? InvocableSoql.NO_POSITIONS;
		}

		/**
		 * @description Checks whether the variant holds the row's key
		 * @param position The variant's position
		 * @return Whether the row passes
		 */
		public override Boolean test(Integer position) {
			return this.rowPositions?.contains(position) != this.isNegated;
		}

		/** @description Indexes every variant's values */
		private void addVariants() {
			for (Integer position = 0; position < this.values?.size(); position++) {
				this.addVariant(position);
			}
		}

		/**
		 * @description Finds the open variants without the row's key, for Not Equals and Not In
		 * Most rows hold none of the variants' keys, so those get the open set itself, not a copy per row
		 * @return Their positions
		 */
		private Set<Integer> findOthers() {
			Boolean hasRowKey = this.rowPositions?.isEmpty() == false;
			return hasRowKey ? this.excludeRowPositions() : this.openPositions;
		}

		/**
		 * @description Copies the open variants, minus those with the row's key
		 * @return Their positions
		 */
		private Set<Integer> excludeRowPositions() {
			Set<Integer> others = this.openPositions?.clone();
			others?.removeAll(this.rowPositions);
			return others;
		}

		/**
		 * @description Indexes a variant's value, or each of its values for In and Not In
		 * @param position The variant's position
		 */
		private void addVariant(Integer position) {
			Object value = this.values?.get(position);
			for (Object element : this.toList(value)) {
				this.addKey(element, position);
			}
		}

		/**
		 * @description Indexes one of a variant's values by its key
		 * @param element A value
		 * @param position The variant's position
		 */
		private void addKey(Object element, Integer position) {
			String key = this.toKey(element);
			Set<Integer> positions = this.positionsByKey?.get(key) ?? new Set<Integer>{};
			positions?.add(position);
			this.positionsByKey?.put(key, positions);
		}

		/**
		 * @description Keys a value like `ValueComparer.toKey`, with '' as null, since SOQL matches '' to blank fields
		 * @param value A value
		 * @return Its key
		 */
		private String toKey(Object value) {
			String key = this.comparer?.toKey(value);
			return String.isEmpty(key) ? null : key;
		}
	}

	/** @description Checks Is Null: whether the field is blank, for true, or has a value, for false */
	private class NullCheckMatcher extends InvocableSoql.ConditionMatcher {
		/** @description The variants whose check is true, which find blank fields */
		private Set<Integer> blankPositions;
		/** @description The variants whose check is false, which find filled fields */
		private Set<Integer> filledPositions;

		/**
		 * @description Groups the variants by check
		 * @param query The query
		 * @param index The condition's index
		 * @param values Each variant's value for the condition, by position
		 */
		private NullCheckMatcher(InvocableSoql.Query query, Integer index, List<Object> values) {
			super(query, index, values);
			this.blankPositions = new Set<Integer>{};
			this.filledPositions = new Set<Integer>{};
			this.isDropped = true;
			this.groupVariants();
		}

		/**
		 * @description Drops a variant that has every row it keeps
		 * @param position The variant's position
		 */
		public override void close(Integer position) {
			super.close(position);
			this.blankPositions?.remove(position);
			this.filledPositions?.remove(position);
		}

		/**
		 * @description Finds the variants whose check the row's value passes
		 * @return Their positions
		 */
		public override Set<Integer> match() {
			return (this.rowValue == null) ? this.blankPositions : this.filledPositions;
		}

		/**
		 * @description Checks the row's value against the variant's check
		 * @param position The variant's position
		 * @return Whether the row passes
		 */
		public override Boolean test(Integer position) {
			return this.values?.get(position) == (this.rowValue == null);
		}

		/** @description Sorts each variant into blank or filled by its check, which is always true or false */
		private void groupVariants() {
			for (Integer position = 0; position < this.values?.size(); position++) {
				this.groupVariant(position);
			}
		}

		/**
		 * @description Sorts a variant into blank or filled by its check
		 * @param position The variant's position
		 */
		private void groupVariant(Integer position) {
			Boolean isNullCheck = (Boolean) this.values?.get(position);
			Set<Integer> positions = isNullCheck ? this.blankPositions : this.filledPositions;
			positions?.add(position);
		}
	}

	/** @description Checks Starts With, Ends With, Contains, and simple Like patterns */
	private class PatternMatcher extends InvocableSoql.ConditionMatcher {
		/** @description Each variant's pattern, indexed so the row's key looks up its matches */
		private InvocableSoql.LikePatternIndex patternIndex;
		/** @description Each variant's pattern, by position */
		private List<InvocableSoql.LikePattern> patterns;
		/** @description The current row's value as a key, computed once for every check of the row */
		private String rowKey;

		/**
		 * @description Parses and indexes each variant's pattern
		 * @param query The query
		 * @param index The condition's index
		 * @param values Each variant's value for the condition, by position
		 */
		private PatternMatcher(InvocableSoql.Query query, Integer index, List<Object> values) {
			super(query, index, values);
			this.isSelective = true;
			this.patternIndex = new InvocableSoql.LikePatternIndex();
			this.patterns = new List<InvocableSoql.LikePattern>{};
			this.addPatterns();
		}

		/**
		 * @description Looks up the patterns the row's value matches
		 * @return Their variants' positions
		 */
		public override Set<Integer> match() {
			return this.patternIndex?.match(this.rowKey);
		}

		/**
		 * @description Keys the row's value
		 * @param row A row from the merged query
		 */
		public override void prepare(SObject row) {
			super.prepare(row);
			this.rowKey = this.comparer?.toKey(this.rowValue);
		}

		/**
		 * @description Matches the row's value against the variant's pattern
		 * @param position The variant's position
		 * @return Whether the row passes
		 */
		public override Boolean test(Integer position) {
			return this.patterns?.get(position)?.matches(this.rowKey);
		}

		/** @description Parses and indexes each variant's pattern */
		private void addPatterns() {
			for (Integer position = 0; position < this.values?.size(); position++) {
				this.addPattern(position);
			}
		}

		/**
		 * @description Parses and indexes a variant's pattern
		 * @param position The variant's position
		 */
		private void addPattern(Integer position) {
			String value = (String) this.values?.get(position);
			InvocableSoql.LikePattern pattern = new InvocableSoql.LikePattern(value);
			this.patterns?.add(pattern);
			this.patternIndex?.add(pattern, position);
		}
	}

	/** @description Checks Greater Than, Less Than, and their Or Equal forms on numbers, dates, and times */
	private class RangeMatcher extends InvocableSoql.ConditionMatcher {
		/** @description Each variant's bound, by position */
		private List<InvocableSoql.RangeBound> bounds;
		/** @description Whether a value equal to the bound passes, as for Greater or Equal */
		private Boolean isInclusive;
		/** @description Whether values above the bound pass, as for Greater Than */
		private Boolean isUpward;
		/** @description Each variant's bound, loosest first, so a row passes a run of them from the start */
		private List<InvocableSoql.RangeBound> loosestFirst;
		/** @description The current row's value as an ordinal, computed once for every check of the row */
		private Decimal rowOrdinal;
		/** @description The variants without a bound, which SOQL passes every row for, even a blank field */
		private Set<Integer> unbounded;

		/**
		 * @description Orders each variant's bound
		 * @param query The query
		 * @param index The condition's index
		 * @param values Each variant's value for the condition, by position
		 */
		private RangeMatcher(InvocableSoql.Query query, Integer index, List<Object> values) {
			super(query, index, values);
			String operator = query?.getOperator(index);
			this.bounds = new List<InvocableSoql.RangeBound>{};
			this.isInclusive = operator?.endsWith('OR_EQUAL') == true;
			this.isUpward = operator?.startsWith('GREATER') == true;
			this.loosestFirst = new List<InvocableSoql.RangeBound>{};
			this.unbounded = new Set<Integer>{};
			this.addBounds();
			this.loosestFirst?.sort();
			// A variant without a bound needs every row, so the merged query can't bound the field
			this.isDropped = this.unbounded?.isEmpty() == false;
		}

		/**
		 * @description Drops a variant that has every row it keeps, so rows stop running past its bound
		 * @param position The variant's position
		 */
		public override void close(Integer position) {
			super.close(position);
			Boolean isUnbounded = this.unbounded?.remove(position) == true;
			if (isUnbounded == false) {
				InvocableSoql.RangeBound bound = this.bounds?.get(position);
				Integer boundIndex = this.loosestFirst?.indexOf(bound);
				this.loosestFirst?.remove(boundIndex);
			}
		}

		/**
		 * @description The loosest bound, so the query reads every row any variant needs
		 * @return The loosest variant's value
		 */
		public override Object getMergedValue() {
			Integer loosestPosition = this.loosestFirst?.get(0)?.position;
			return this.values?.get(loosestPosition);
		}

		/**
		 * @description Collects the bounds the row's value passes, from the loosest until one fails
		 * Also the variants without a bound, which pass every row
		 * @return Their variants' positions; only those without a bound for a blank field
		 */
		public override Set<Integer> match() {
			Set<Integer> matched = this.unbounded?.clone();
			Integer boundIndex = 0;
			Boolean isPassing = this.rowOrdinal != null;
			while (isPassing && boundIndex < this.loosestFirst?.size()) {
				InvocableSoql.RangeBound bound = this.loosestFirst?.get(boundIndex++);
				isPassing = this.addIfPassing(matched, bound);
			}
			return matched;
		}

		/**
		 * @description Orders the row's value
		 * @param row A row from the merged query
		 */
		public override void prepare(SObject row) {
			super.prepare(row);
			this.rowOrdinal = this.comparer?.toOrdinal(this.rowValue);
		}

		/**
		 * @description Compares the row's value with the variant's bound
		 * @param position The variant's position
		 * @return Whether the row passes: always without a bound; null for a blank field, which SOQL treats as unknown
		 */
		public override Boolean test(Integer position) {
			Decimal bound = this.bounds?.get(position)?.ordinal;
			Boolean isPassing;
			if (bound == null) {
				isPassing = true;
			} else if (this.rowOrdinal == null) {
				isPassing = null;
			} else {
				isPassing = this.passes(bound);
			}
			return isPassing;
		}

		/**
		 * @description Compares the row's value with a bound by the operator
		 * @param bound A bound, per `InvocableSoql.ValueComparer.toOrdinal`
		 * @return Whether the row's value passes
		 */
		private Boolean passes(Decimal bound) {
			return (this.rowOrdinal == bound) ? this.isInclusive : (this.rowOrdinal > bound) == this.isUpward;
		}

		/**
		 * @description Adds a bound's variant, if the row's value passes the bound
		 * @param matched The variants the row passes so far, which receive this one
		 * @param bound The next bound, loosest first
		 * @return Whether the row passes, so tighter bounds still need checking
		 */
		private Boolean addIfPassing(Set<Integer> matched, InvocableSoql.RangeBound bound) {
			Boolean isPassing = this.passes(bound?.ordinal);
			if (isPassing) {
				matched?.add(bound?.position);
			}
			return isPassing;
		}

		/** @description Adds each variant's bound */
		private void addBounds() {
			// Greater Than's loosest bound is its lowest, and Less Than's its highest
			Integer direction = this.isUpward ? 1 : -1;
			for (Integer position = 0; position < this.values?.size(); position++) {
				this.addBound(position, direction);
			}
		}

		/**
		 * @description Adds a variant's bound, or marks it unbounded when its value is blank
		 * @param position The variant's position
		 * @param direction 1 to sort lowest first, or -1 for highest first
		 */
		private void addBound(Integer position, Integer direction) {
			Object value = this.values?.get(position);
			Decimal ordinal = this.comparer?.toOrdinal(value);
			InvocableSoql.RangeBound bound = new InvocableSoql.RangeBound(ordinal, position, direction);
			this.bounds?.add(bound);
			if (ordinal == null) {
				this.unbounded?.add(position);
			} else {
				this.loosestFirst?.add(bound);
			}
		}
	}

	/** @description A variant's range bound, sorted loosest first */
	private class RangeBound implements Comparable {
		/** @description 1 to sort lowest first, or -1 for highest first */
		private Integer direction;
		/** @description The bound, per `InvocableSoql.ValueComparer.toOrdinal`; null when blank */
		private Decimal ordinal;
		/** @description Its variant's position */
		private Integer position;

		/**
		 * @description Holds a bound
		 * @param ordinal The bound, per `InvocableSoql.ValueComparer.toOrdinal`
		 * @param position Its variant's position
		 * @param direction 1 to sort lowest first, or -1 for highest first
		 */
		private RangeBound(Decimal ordinal, Integer position, Integer direction) {
			this.direction = direction;
			this.ordinal = ordinal;
			this.position = position;
		}

		/**
		 * @description Sorts by bound, in the direction
		 * @param other Another bound
		 * @return Negative to sort this first, positive to sort it after, or 0
		 */
		public Integer compareTo(Object other) {
			Decimal otherOrdinal = ((InvocableSoql.RangeBound) other)?.ordinal;
			Integer greater = (this.ordinal > otherOrdinal) ? 1 : 0;
			Integer order = (this.ordinal < otherOrdinal) ? -1 : greater;
			return order * this.direction;
		}
	}

	/** @description A distinct set of values in a batch: the interviews that share it share its query and rows */
	private class Variant {
		/** @description The variant's query with its values, rendered once for all its interviews */
		private String queryString;
		/** @description Null until a query fills it, so the batch can tell which variants still need one */
		private List<SObject> records;
		/** @description Each value as JSON, to tell variants apart and find the conditions that differ */
		private List<String> valueKeys;
		/** @description One value per condition, ready to bind */
		private List<Object> values;

		/**
		 * @description Serializes each value once, for comparing variants
		 * @param values One value per condition
		 */
		private Variant(List<Object> values) {
			this.values = values;
			this.valueKeys = this.serializeValues();
		}

		/**
		 * @description Serializes each value
		 * @return Each value as JSON, in condition order
		 */
		private List<String> serializeValues() {
			List<String> keys = new List<String>{};
			for (Object value : this.values) {
				String valueKey = JSON.serialize(value);
				keys?.add(valueKey);
			}
			return keys;
		}
	}
}
