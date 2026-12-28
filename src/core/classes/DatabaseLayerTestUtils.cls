/** @description Shared test helpers: plugin spies, parameter mocks, users, and fake governor limits */
@IsTest
global class DatabaseLayerTestUtils {
	// **** CONSTANTS **** //
	/** @description Records the calls SamplePlugin's DML hooks receive */
	public static final PreAndPostProcessorSpy DmlPluginSpy = new PreAndPostProcessorSpy();
	/** @description Records the calls SamplePlugin's email hooks receive */
	public static final PreAndPostProcessorSpy EmailPluginSpy = new PreAndPostProcessorSpy();
	/** @description Records the calls SamplePlugin's SOQL hooks receive */
	public static final PreAndPostProcessorSpy SoqlPluginSpy = new PreAndPostProcessorSpy();

	// **** MEMBERS **** //
	/** @description Users inserted so far, which keeps each username unique within a run */
	private static Integer userCount;

	static {
		DatabaseLayerTestUtils.userCount = 0;
	}

	// **** PUBLIC **** //
	/**
	 * @description Mocks the DmlPreAndPostProcessor and SoqlPreAndPostProcessor parameters, then reloads the plugins
	 * @param className The fully-qualified Apex class name to use for both DML and SOQL pre/post processing
	 */
	global static void initDmlAndSoqlPlugins(String className) {
		DatabaseLayerTestUtils.mockParameter('DmlPreAndPostProcessor', className);
		DatabaseLayerTestUtils.mockParameter('SoqlPreAndPostProcessor', className);
		DatabaseLayer.Plugins.init();
	}

	/**
	 * @description Mocks the EmailPreAndPostProcessor parameter, then reloads the plugins
	 * @param className The fully-qualified Apex class name to use for email pre/post processing
	 */
	global static void initEmailPlugin(String className) {
		DatabaseLayerTestUtils.mockParameter('EmailPreAndPostProcessor', className);
		DatabaseLayer.Plugins.init();
	}

	/**
	 * @description Mocks a DatabaseLayerParameter__mdt record, keeping any already mocked, and clears the cached values
	 * Doesn't reload the plugins: callers that need it call `DatabaseLayer.Plugins.init()` themselves
	 * @param developerName The parameter's DeveloperName, ex: `SoqlQuoteAllStrings`
	 * @param value The parameter's value, ex: `true`
	 */
	public static void mockParameter(String developerName, String value) {
		DatabaseLayerParameter__mdt parameter = new DatabaseLayerParameter__mdt(
			DeveloperName = developerName,
			Value__c = value
		);
		MockCmdt.mock(DatabaseLayerParameter__mdt.SObjectType)?.add(parameter);
		DatabaseLayer.Utils?.resetParameters();
	}

	/**
	 * @description Builds a plain text email to one address
	 * @param address The To address
	 * @return An unsent email
	 */
	public static Messaging.SingleEmailMessage initEmail(String address) {
		Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
		email.setPlainTextBody('Testing');
		email.setSubject('Testing');
		email.setToAddresses(new List<String>{ address });
		return email;
	}

	/**
	 * @description Builds a lead with an Email, for subscriber orgs whose validation rules require one
	 * @return An unsaved lead
	 */
	public static Lead initLead() {
		return new Lead(
			Company = 'Tharsis Inc.',
			Email = 'jdoe@tharsis.inc.invalid',
			FirstName = 'John',
			LastName = 'Doe'
		);
	}

	/**
	 * @description Inserts a user with a profile, for `System.runAs` tests of what the profile can access
	 * @param profileName The profile's name, ex: 'Standard User'
	 * @return The user
	 */
	public static User insertUser(String profileName) {
		// Inline SOQL and DML, since tests that mock DatabaseLayer still need a real user
		Profile userProfile = [SELECT Id FROM Profile WHERE Name = :profileName LIMIT 1];
		String username = DatabaseLayerTestUtils.buildUsername();
		User testUser = new User(
			Alias = 'testuser',
			EmailEncodingKey = 'UTF-8',
			Email = 'test@example.com.invalid',
			LanguageLocaleKey = 'en_US',
			LastName = profileName,
			LocaleSidKey = 'en_US',
			ProfileId = userProfile?.Id,
			TimeZoneSidKey = 'America/New_York',
			Username = username
		);
		insert testUser;
		return testUser;
	}

	/** @description Mocks `SoqlQuoteAllStrings` off, so a test of the default doesn't depend on the org's value */
	public static void passLiteralsThrough() {
		DatabaseLayerTestUtils.mockQuoteAllStrings('false');
	}

	/** @description Mocks the `SoqlQuoteAllStrings` parameter on, so every String value but a bind is quoted */
	public static void quoteAllStrings() {
		DatabaseLayerTestUtils.mockQuoteAllStrings('true');
	}

	/**
	 * @description Replaces the governor limits the guards read with a fake that reports nothing spent
	 * Lets a test spend a budget without running real queries or DML
	 * @return The fake, whose spent budgets the test sets
	 */
	public static FakeLimits useFakeLimits() {
		FakeLimits fake = new FakeLimits();
		DatabaseLayer.Utils.Limits = fake;
		return fake;
	}

	// **** PRIVATE **** //
	/**
	 * @description Mocks the `SoqlQuoteAllStrings` parameter with a value
	 * @param value The parameter's value, ex: `true`
	 */
	private static void mockQuoteAllStrings(String value) {
		DatabaseLayerTestUtils.mockParameter('SoqlQuoteAllStrings', value);
		DatabaseLayer.Plugins.init();
	}

	/**
	 * @description Usernames are unique across every org, so the org Id and a random number keep parallel runs apart
	 * @return A username no other test user has
	 */
	private static String buildUsername() {
		DatabaseLayerTestUtils.userCount++;
		String orgId = UserInfo.getOrganizationId();
		Integer salt = Crypto.getRandomInteger();
		return 'user' + DatabaseLayerTestUtils.userCount + '.' + orgId + '.' + salt + '@example.com.invalid';
	}

	// **** INNER TYPES **** //
	/** @description Reports the governor limits a test sets as spent, in place of the transaction's real usage */
	public class FakeLimits extends DatabaseLayerUtils.Limits {
		/** @description The relationship subqueries to report as spent */
		public Integer aggregateQueries;
		/** @description The DML rows to report as spent */
		public Integer dmlRows;
		/** @description The DML statements to report as spent */
		public Integer dmlStatements;
		/** @description The Messaging.sendEmail and sendEmailMessage calls to report as spent */
		public Integer emailInvocations;
		/** @description The cursor fetch calls to report as spent */
		public Integer fetchCalls;
		/** @description The SOQL queries to report as spent */
		public Integer queries;
		/** @description The SOQL query rows to report as spent */
		public Integer queryRows;

		/** @description Reports nothing spent until the test sets a budget */
		private FakeLimits() {
			this.aggregateQueries = 0;
			this.dmlRows = 0;
			this.dmlStatements = 0;
			this.emailInvocations = 0;
			this.fetchCalls = 0;
			this.queries = 0;
			this.queryRows = 0;
		}

		/**
		 * @description Reports the fake relationship subqueries
		 * @return The relationship subqueries to report as spent
		 */
		protected override Integer getAggregateQueries() {
			return this.aggregateQueries;
		}

		/**
		 * @description Reports the fake DML rows
		 * @return The DML rows to report as spent
		 */
		protected override Integer getDmlRows() {
			return this.dmlRows;
		}

		/**
		 * @description Reports the fake DML statements
		 * @return The DML statements to report as spent
		 */
		protected override Integer getDmlStatements() {
			return this.dmlStatements;
		}

		/**
		 * @description Reports the fake email invocations
		 * @return The Messaging.sendEmail and sendEmailMessage calls to report as spent
		 */
		protected override Integer getEmailInvocations() {
			return this.emailInvocations;
		}

		/**
		 * @description Reports the fake cursor fetch calls
		 * @return The cursor fetch calls to report as spent
		 */
		protected override Integer getFetchCallsOnApexCursor() {
			return this.fetchCalls;
		}

		/**
		 * @description Reports the fake SOQL queries
		 * @return The SOQL queries to report as spent
		 */
		protected override Integer getQueries() {
			return this.queries;
		}

		/**
		 * @description Reports the fake SOQL query rows
		 * @return The SOQL query rows to report as spent
		 */
		protected override Integer getQueryRows() {
			return this.queryRows;
		}
	}

	/** @description Counts the calls a plugin's hooks receive, so tests can check when the framework calls them */
	public class PreAndPostProcessorSpy {
		/** @description The most recent DML request passed to the pre-processing method */
		public Dml.Request lastDmlRequest { get; private set; }
		/** @description Number of times the pre-processing method was called */
		public Integer numPreCalls { get; private set; }
		/** @description Number of times the post-processing method was called */
		public Integer numPostCalls { get; private set; }
		/** @description Number of times the error processing method was called */
		public Integer numErrorCalls { get; private set; }

		/** @description Starts with no calls counted */
		private PreAndPostProcessorSpy() {
			this.numPreCalls = 0;
			this.numPostCalls = 0;
			this.numErrorCalls = 0;
		}

		/**
		 * @description Asserts how many times the plugin ran each of its hooks
		 * @param preCalls The expected # of pre-processing calls
		 * @param errorCalls The expected # of error processing calls
		 * @param postCalls The expected # of post-processing calls
		 */
		public void assertCalls(Integer preCalls, Integer errorCalls, Integer postCalls) {
			Assert.areEqual(preCalls, this.numPreCalls, 'Wrong number of pre-processing calls');
			Assert.areEqual(errorCalls, this.numErrorCalls, 'Wrong number of error processing calls');
			Assert.areEqual(postCalls, this.numPostCalls, 'Wrong number of post-processing calls');
		}
	}

	/** @description A plugin for DML, email, and SOQL that counts its calls in each one's spy */
	public virtual class SamplePlugin implements Dml.PreAndPostProcessor, Emails.PreAndPostProcessor, Soql.PreAndPostProcessor {
		/**
		 * @description Counts the call and keeps the request
		 * @param request The DML request being processed
		 */
		public void processPreDml(Dml.Request request) {
			// Should be able to serialize the Dml.Request object:
			JSON.serialize(request, true);
			DatabaseLayerTestUtils.DmlPluginSpy.lastDmlRequest = request;
			DatabaseLayerTestUtils.DmlPluginSpy.numPreCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The DML request that was processed
		 * @param databaseResults The results from the DML operation
		 */
		public void processPostDml(Dml.Request request, List<Object> databaseResults) {
			DatabaseLayerTestUtils.DmlPluginSpy.numPostCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The DML request that failed
		 * @param error The exception that occurred
		 */
		public void processDmlError(Dml.Request request, Exception error) {
			DatabaseLayerTestUtils.DmlPluginSpy.numErrorCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The email request being processed
		 */
		public void processPreEmail(Emails.Request request) {
			// Should be able to serialize the Emails.Request object:
			JSON.serialize(request, true);
			DatabaseLayerTestUtils.EmailPluginSpy.numPreCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The email request that was processed
		 * @param results The results from the email operation
		 */
		public void processPostEmail(Emails.Request request, Object results) {
			DatabaseLayerTestUtils.EmailPluginSpy.numPostCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The email request that failed
		 * @param error The exception that occurred
		 */
		public void processEmailError(Emails.Request request, Exception error) {
			DatabaseLayerTestUtils.EmailPluginSpy.numErrorCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The SOQL request being processed
		 */
		public void processPreSoql(Soql.Request request) {
			// Should be able to serialize the Soql.Request object:
			JSON.serialize(request, true);
			DatabaseLayerTestUtils.SoqlPluginSpy.numPreCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The SOQL request that was processed
		 * @param results The results from the SOQL operation
		 */
		public void processPostSoql(Soql.Request request, Object results) {
			DatabaseLayerTestUtils.SoqlPluginSpy.numPostCalls += 1;
		}

		/**
		 * @description Counts the call
		 * @param request The SOQL request that failed
		 * @param error The exception that occurred
		 */
		public void processSoqlError(Soql.Request request, Exception error) {
			DatabaseLayerTestUtils.SoqlPluginSpy.numErrorCalls += 1;
		}
	}
}
