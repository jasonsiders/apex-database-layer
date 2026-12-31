/** @description Returns a simulator's results instead of querying, for one query or for every query */
@IsTest
global class MockSoql extends Soql {
	// **** CONSTANTS **** //
	/** @description The platform names unaliased aggregate columns with this prefix and the column's index */
	private static final String AGGREGATE_KEY_PREFIX = 'expr';

	// **** MEMBERS **** //
	/** @description Simulates this query, in place of the global simulator */
	private transient MockSoql.Simulator currentMock;

	// **** PUBLIC **** //
	/**
	 * @description Built by DatabaseLayer.Soql once mocks are enabled
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockSoql(DatabaseLayer factory) {
		super(factory);
	}

	/**
	 * @description Built by DatabaseLayer.Soql once mocks are enabled
	 * @param factory The DatabaseLayer factory instance
	 * @param queryString The raw SOQL query string to parse
	 */
	public MockSoql(DatabaseLayer factory, String queryString) {
		super(queryString);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Soql.setGlobalMock()` instead, which this calls; it will be removed in v5.0.0
	 * Sets a global mock simulator to be used for all SOQL queries unless overridden
	 * @param simulator The simulator to use for mocking queries
	 * @return The configured simulator instance
	 */
	global static MockSoql.Simulator setGlobalMock(MockSoql.Simulator simulator) {
		return MockDatabase.Soql?.setGlobalMock(simulator);
	}

	/**
	 * @description Deprecated: use `MockDatabase.Soql.setGlobalMock()` instead, which this calls; it will be removed in v5.0.0
	 * Creates and sets a new StaticResults global mock with fluent interface
	 * @return A StaticResults instance for method chaining
	 */
	global static MockSoql.StaticResults setGlobalMock() {
		return MockDatabase.Soql?.setGlobalMock();
	}

	/**
	 * @description Builds a request that runs the query's simulator instead of querying
	 * @param operation The type of query to run
	 * @return A MockSoql.Request for the operation
	 */
	public override Soql.Request initRequest(Soql.Operation operation) {
		MockSoql.Simulator simulator = this.getSimulator();
		return new MockSoql.Request(this, operation, simulator);
	}

	/**
	 * @description Sets a mock simulator for this specific query instance
	 * @param simulator The simulator to use for this query
	 * @return The configured simulator instance
	 */
	global MockSoql.Simulator setMock(MockSoql.Simulator simulator) {
		this.currentMock = simulator;
		return this.currentMock;
	}

	/**
	 * @description Creates and sets a new StaticResults mock for this query instance
	 * @return A StaticResults instance for method chaining
	 */
	global MockSoql.StaticResults setMock() {
		MockSoql.StaticResults simulator = new MockSoql.StaticResults();
		this.setMock(simulator);
		return simulator;
	}

	// **** PRIVATE **** //
	/**
	 * @description A query's own simulator wins over the global one
	 * @return The simulator for this query, or null if there is none
	 */
	private MockSoql.Simulator getSimulator() {
		return this.currentMock ?? MockDatabase.Soql?.globalMock;
	}

	// **** INNER TYPES **** //
	/** @description Lets tests build aggregate results, which the platform can't construct */
	global class AggregateResult extends Soql.AggregateResult {
		/** @description Counts unaliased columns, which sets the next generated alias */
		private Integer numUnaliasedKeys;

		/** @description Builds an empty result */
		global AggregateResult() {
			super(null);
			this.numUnaliasedKeys = 0;
		}

		/**
		 * @description Adds a parameter with a specific alias to the aggregate result
		 * @param alias The alias for the parameter
		 * @param value The value of the parameter
		 * @return This AggregateResult instance for method chaining
		 */
		global AggregateResult addParameter(String alias, Object value) {
			this.params?.put(alias, value);
			this.incrementUnaliasedKeyCount(alias);
			return this;
		}

		/**
		 * @description Names the parameter as the platform names an unaliased column: `expr0`, `expr1`, and so on
		 * @param value The value of the parameter
		 * @return This AggregateResult instance for method chaining
		 */
		global AggregateResult addParameter(Object value) {
			String key = AGGREGATE_KEY_PREFIX + this.numUnaliasedKeys;
			return this.addParameter(key, value);
		}

		/**
		 * @description Counts the key if it uses the unaliased prefix, so the next generated alias doesn't reuse it
		 * @param key The parameter's alias
		 */
		private void incrementUnaliasedKeyCount(String key) {
			if (key?.startsWith(AGGREGATE_KEY_PREFIX) == true) {
				this.numUnaliasedKeys++;
			}
		}
	}

	/** @description Fetches from the simulated records, since a real Database.Cursor needs a real query */
	global class Cursor extends Soql.Cursor {
		/** @description The simulated query's records */
		private List<SObject> records;

		/**
		 * @description Private, since only MockSoql.Request builds one
		 * @param records The simulated query's records, which the cursor fetches from
		 */
		private Cursor(List<SObject> records) {
			super(null);
			this.cursor = this.initMockCursor();
			this.records = records;
		}

		/**
		 * @description Checks the limits and arguments like a real cursor, then returns the records in that range
		 * @param position The index of the first record to fetch
		 * @param count The number of records to fetch
		 * @return The fetched records
		 * @throws DatabaseLayer.LimitException When the fetch would exceed a fetch call, query, or row limit
		 * @throws Soql.InvalidParameterValueException If either argument is negative, or the range is out of bounds
		 */
		global override List<SObject> fetch(Integer position, Integer count) {
			this.checkFetchLimits(count);
			this.validateFetch(position, count);
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getFetchCosts(count);
			DatabaseLayerLimits.record(costs);
			return (List<SObject>) this.slice(this.records, position, count);
		}

		/**
		 * @description Counts the simulated records, as a real cursor counts its query's rows
		 * @return The number of simulated records
		 */
		global override Integer getNumRecords() {
			return this.records?.size() ?? 0;
		}

		/**
		 * @description Fakes a Database.Cursor, so Soql.Cursor.getCursor() returns a non-null object
		 * @return A Database.Cursor with a plausible queryId
		 */
		private Database.Cursor initMockCursor() {
			Id mockId = MockRecord.initRecordId(User.SObjectType);
			// A cursor's queryId has 15 characters, and always starts with the same key prefix
			String queryId = '0r8' + String.valueOf(mockId)?.right(12);
			Map<String, Object> cursorValues = new Map<String, Object>{ 'queryId' => queryId };
			String serialized = JSON.serialize(cursorValues);
			return (Database.Cursor) JSON.deserialize(serialized, Database.Cursor.class);
		}

		/**
		 * @description Apex lists have no slice method; unlike JS slice(), the last argument is a count, not an index
		 * @param input The objects to retrieve from
		 * @param first The index of the first object to retrieve
		 * @param numElements The maximum number of objects to retrieve
		 * @return The retrieved objects, in a list of the same type as the input, or null if the input is null
		 */
		private List<Object> slice(List<Object> input, Integer first, Integer numElements) {
			// Clearing a clone keeps the input's runtime list type (ex., List<Account>)
			List<Object> results = input?.clone();
			results?.clear();
			Integer inputSize = input?.size() ?? 0;
			Integer endIndex = Math.min(first + numElements, inputSize);
			for (Integer index = first; index < endIndex; index++) {
				results?.add(input?.get(index));
			}
			return results;
		}

		/**
		 * @description Throws what a real cursor throws for the same invalid arguments
		 * @param position The index of the first record to fetch
		 * @param count The number of records to fetch
		 * @throws System.NullPointerException If either argument is null
		 * @throws Soql.InvalidParameterValueException If either argument is negative, or the range is out of bounds
		 */
		private void validateFetch(Integer position, Integer count) {
			this.validateFetchArgumentsAreNotNull(position, count);
			this.validateFetchArgumentsAreNotNegative(position, count);
			this.validateFetchArgumentsAreInBounds(position, count);
		}

		/**
		 * @description Throws a real cursor's message, which a plain NullPointerException wouldn't have
		 * @param position The index of the first record to fetch
		 * @param count The number of records to fetch
		 * @throws System.NullPointerException If either argument is null
		 */
		private void validateFetchArgumentsAreNotNull(Integer position, Integer count) {
			if (position == null || count == null) {
				System.Exception error = new System.NullPointerException();
				error?.setMessage('Attempt to de-reference a null object');
				throw error;
			}
		}

		/**
		 * @description Rejects negative arguments, as a real cursor does
		 * @param position The index of the first record to fetch
		 * @param count The number of records to fetch
		 * @throws Soql.InvalidParameterValueException If either argument is negative
		 */
		private void validateFetchArgumentsAreNotNegative(Integer position, Integer count) {
			if (position < 0) {
				String message = 'Start position cannot be a negative value: ' + position;
				Soql.InvalidParameterValueException error = new Soql.InvalidParameterValueException(message);
				throw error;
			} else if (count < 0) {
				String message = 'Fetch size cannot be a negative value: ' + count;
				Soql.InvalidParameterValueException error = new Soql.InvalidParameterValueException(message);
				throw error;
			}
		}

		/**
		 * @description Rejects a range past the last record, as a real cursor does
		 * @param position The index of the first record to fetch
		 * @param count The number of records to fetch
		 * @throws Soql.InvalidParameterValueException If the range ends past the last record
		 */
		private void validateFetchArgumentsAreInBounds(Integer position, Integer count) {
			Integer maxIndexToFetch = (position + count);
			Integer upperBound = this.records?.size();
			if (maxIndexToFetch > upperBound) {
				String message = 'Fetch beyond bound detected: ' + maxIndexToFetch;
				Soql.InvalidParameterValueException error = new Soql.InvalidParameterValueException(message);
				throw error;
			}
		}
	}

	/**
	 * @description getLocator() returns null, since a Database.QueryLocator can't be mocked
	 * So Database.executeBatch can't run one; test a batch's start, execute and finish methods directly instead
	 */
	global class QueryLocator extends Soql.QueryLocator {
		/** @description The simulated query's SOQL */
		private String query;
		/** @description The simulated query's records */
		private List<SObject> records;

		/**
		 * @description Private, since only MockSoql.Request builds one
		 * @param query The simulated query's SOQL
		 * @param records The simulated query's records, which the locator iterates
		 */
		private QueryLocator(String query, List<SObject> records) {
			super(null);
			this.query = query;
			this.records = records;
		}

		/**
		 * @description Returns the simulated query's SOQL, as a real locator does
		 * @return The simulated query's SOQL
		 */
		global override String getQuery() {
			return this.query;
		}

		/**
		 * @description Iterates the simulated records, in place of the real locator's query
		 * @return An iterator over the simulated records
		 */
		global override System.Iterator<SObject> iterator() {
			return new MockSoql.QueryLocatorIterator(this.records);
		}
	}

	/** @description Iterates a mock QueryLocator's records, as the platform iterates a real one's query results */
	global class QueryLocatorIterator implements System.Iterator<SObject> {
		/** @description The index of the next record to return */
		private Integer index;
		/** @description The records to iterate */
		private List<SObject> records;

		/**
		 * @description Private, since callers get one from MockSoql.QueryLocator.iterator()
		 * @param records The list of records to iterate over
		 */
		private QueryLocatorIterator(List<SObject> records) {
			this.index = 0;
			this.records = records;
		}

		/**
		 * @description Checks if there are more records to iterate over
		 * @return True if there are more records, false otherwise
		 */
		global Boolean hasNext() {
			return this.index < this.records?.size();
		}

		/**
		 * @description Returns the next record in the iteration
		 * @return The next SObject record
		 * @throws System.NoSuchElementException If no more elements exist
		 */
		global SObject next() {
			if (this.hasNext() == true) {
				return this.records?.get(this.index++);
			} else {
				System.NoSuchElementException error = new System.NoSuchElementException(
					'Iterator has no more elements.'
				);
				throw error;
			}
		}
	}

	/** @description Runs the query's simulator in place of each real query operation */
	public class Request extends Soql.Request {
		/** @description Supplies the results, or null for an empty result */
		private transient MockSoql.Simulator simulator;

		/**
		 * @description Private, since only MockSoql.initRequest builds one
		 * @param query The Soql query instance
		 * @param operation The operation type being performed
		 * @param simulator The simulator instance for mock behavior
		 */
		private Request(Soql query, Soql.Operation operation, MockSoql.Simulator simulator) {
			super(query, operation);
			this.isMockSoql = true;
			this.simulator = simulator;
		}

		/**
		 * @description Checks the limits, then records the costs, since a simulated query spends no real limits
		 * @throws DatabaseLayer.LimitException When the operation would exceed a limit
		 */
		protected override void checkLimits() {
			super.checkLimits();
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getLimitCosts();
			DatabaseLayerLimits.record(costs);
		}

		/**
		 * @description Executes an aggregate query using the mock simulator
		 * @return List of aggregate results from the simulation
		 */
		public override List<Soql.AggregateResult> doAggregateQuery() {
			return (List<Soql.AggregateResult>) this.simulate() ?? new List<Soql.AggregateResult>{};
		}

		/**
		 * @description Executes a count query using the mock simulator
		 * @return Count of records from the simulation
		 */
		public override Integer doCountQuery() {
			return ((List<SObject>) this.doQuery())?.size() ?? 0;
		}

		/**
		 * @description Creates a mock cursor for iterating through query results
		 * @return A MockSoql.Cursor instance
		 */
		public override Soql.Cursor doGetCursor() {
			// Simulates the records here, since running the query would check the query limit a cursor doesn't spend
			List<SObject> records = (List<SObject>) this.doQuery();
			return new MockSoql.Cursor(records);
		}

		/**
		 * @description Creates a mock query locator for batch processing
		 * @return A MockSoql.QueryLocator instance
		 */
		public override Soql.QueryLocator doGetQueryLocator() {
			// Simulates the records here, since running the query again would repeat the plugins and the limit check
			List<SObject> records = (List<SObject>) this.doQuery();
			return new MockSoql.QueryLocator(this.queryString, records);
		}

		/**
		 * @description Executes a query using the mock simulator
		 * @return Query results from the simulation
		 */
		public override Object doQuery() {
			return this.simulate() ?? new List<SObject>{};
		}

		/**
		 * @description Runs the simulator logic to generate mock query results
		 * @return Simulated query results, or null if there is no simulator
		 */
		private Object simulate() {
			return this.simulator?.simulateQuery(this.query);
		}
	}

	/** @description Implement this to return results that depend on the query, ex: by its FROM object */
	global interface Simulator {
		/**
		 * @description Simulates a SOQL query execution and returns mock results
		 * @param queryToMock The SOQL query being mocked
		 * @return List of objects representing query results
		 */
		List<Object> simulateQuery(Soql queryToMock);
	}

	/** @description The SOQL share of MockDatabase: the simulator for every query without one of its own */
	global class State {
		/** @description Simulates every query that has no simulator of its own */
		private MockSoql.Simulator globalMock;

		/** @description Private, since callers read the current one from MockDatabase.Soql */
		@TestVisible
		private State() {
		}

		/**
		 * @description Sets a global mock simulator to be used for all SOQL queries unless overridden
		 * @param simulator The simulator to use for mocking queries
		 * @return The configured simulator instance
		 */
		global MockSoql.Simulator setGlobalMock(MockSoql.Simulator simulator) {
			this.globalMock = simulator;
			return simulator;
		}

		/**
		 * @description Creates and sets a new StaticResults global mock with fluent interface
		 * @return A StaticResults instance for method chaining
		 */
		global MockSoql.StaticResults setGlobalMock() {
			MockSoql.StaticResults simulator = new MockSoql.StaticResults();
			this.setGlobalMock(simulator);
			return simulator;
		}
	}

	/** @description Returns the same results, or throws the same error, for every query it simulates */
	global class StaticResults implements MockSoql.Simulator {
		/** @description Thrown in place of returning results, if set */
		private Exception error;
		/** @description Returned for every query, unless an error is set */
		private List<Object> results;

		/** @description Private, since callers get one from the 0-arg setGlobalMock or setMock */
		private StaticResults() {
		}

		/**
		 * @description Configures the simulator to throw the specified exception
		 * @param error The exception to throw when the query is executed
		 * @return This StaticResults instance for method chaining
		 */
		global MockSoql.StaticResults withError(Exception error) {
			this.error = error;
			return this;
		}

		/**
		 * @description Configures the simulator to throw a generic QueryException
		 * @return This StaticResults instance for method chaining
		 */
		global MockSoql.StaticResults withError() {
			System.QueryException error = new System.QueryException();
			return this.withError(error);
		}

		/**
		 * @description Configures the simulator to return the specified results
		 * @param results The list of objects to return when the query is executed
		 * @return This StaticResults instance for method chaining
		 */
		global MockSoql.StaticResults withResults(List<Object> results) {
			this.results = results;
			return this;
		}

		/**
		 * @description Throws the configured error if there is one, else returns the configured results
		 * @param queryToMock The SOQL query being simulated
		 * @return The configured results
		 * @throws Exception The configured error, if set
		 */
		global List<Object> simulateQuery(Soql queryToMock) {
			if (this.error != null) {
				Exception configuredError = this.error;
				throw configuredError;
			} else {
				return this.results;
			}
		}
	}
}
