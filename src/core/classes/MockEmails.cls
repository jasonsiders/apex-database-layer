/**
 * @description Records email operations instead of running them, and fails them on demand
 * Tests check what was sent without depending on the org's email deliverability, daily limits, or Draft Emails
 */
@IsTest
global class MockEmails extends Emails {
	// **** CONSTANTS **** //
	/** @description Checked against every attempt in order; the first one that returns an error fails the attempt */
	global static final List<MockEmails.ConditionalFailure> FAILURES;
	/** @description Every email and draft that sent, and each draft's result */
	global static final MockEmails.EmailHistory SENT;
	/** @description The most bodies one renderEmailTemplate call takes */
	private static final Integer MAX_BODIES = 10;
	/** @description The message of the System.HandledException a failed reserve throws, as the platform words it */
	private static final String DAILY_LIMIT_MESSAGE = 'The daily limit for the org would be exceeded by this request';
	/** @description The message of the System.IllegalArgumentException a send of a null list throws */
	private static final String NULL_LIST_MESSAGE = 'null is not a valid list.';
	/** @description The message of the System.EmailTemplateRenderException a render of too many bodies throws */
	private static final String TOO_MANY_BODIES_MESSAGE = 'LIMIT_EXCEEDED: Too many template bodies for request.';

	static {
		FAILURES = new List<MockEmails.ConditionalFailure>{};
		SENT = new MockEmails.EmailHistory();
	}

	// **** PUBLIC **** //
	/**
	 * @description Built by DatabaseLayer; tests reach it via DatabaseLayer.Emails after enabling mocks
	 * @param factory The DatabaseLayer factory instance
	 */
	public MockEmails(DatabaseLayer factory) {
		super(factory);
	}

	/** @description Clears every recorded email and draft */
	global static void eraseHistory() {
		MockEmails.SENT?.erase();
	}

	/**
	 * @description Builds a Messaging.SendEmailError, which has no public constructor, for a ConditionalFailure
	 * @param statusCode The error's code, ex: SINGLE_EMAIL_LIMIT_EXCEEDED
	 * @param message The error's message
	 * @return The error
	 */
	global static Messaging.SendEmailError initError(System.StatusCode statusCode, String message) {
		Map<String, Object> error = new Map<String, Object>{
			'fields' => new List<String>{},
			'message' => message,
			'statusCode' => statusCode?.name()
		};
		String serializedError = JSON.serialize(error);
		return (Messaging.SendEmailError) JSON.deserialize(serializedError, Messaging.SendEmailError.class);
	}

	/** @description Replaces any other failures, so every email operation fails */
	global static void shouldFail() {
		MockEmails.shouldSucceed();
		MockEmails.ConditionalFailure failure = new MockEmails.BaseFailure();
		MockEmails.shouldFailIf(failure);
	}

	/**
	 * @description Adds a conditional failure rule to the mock email operations
	 * @param failure The conditional failure that decides which attempts fail
	 */
	global static void shouldFailIf(MockEmails.ConditionalFailure failure) {
		MockEmails.FAILURES?.add(failure);
	}

	/** @description Clears all failure conditions, so every email operation succeeds */
	global static void shouldSucceed() {
		MockEmails.FAILURES?.clear();
	}

	/**
	 * @description Builds a request that simulates the operation instead of running it
	 * @param operation The operation to simulate
	 * @return A MockEmails.Request for the operation
	 */
	protected override Emails.Request initRequest(Emails.Operation operation) {
		return new MockEmails.Request(operation);
	}

	/** @description One email, draft, reserve, or render that a ConditionalFailure can fail */
	global class Attempt {
		/** @description The operation's request, ex: to check its operation or parameters */
		global Emails.Request request { get; private set; }
		/** @description The email being sent; SEND_EMAIL only */
		global Messaging.Email email { get; private set; }
		/** @description The draft being sent; SEND_EMAIL_MESSAGE only */
		global Id emailMessageId { get; private set; }

		/**
		 * @description An attempt of a reserve or render, which has one attempt per call
		 * @param request The operation's request
		 */
		private Attempt(Emails.Request request) {
			this.request = request;
		}

		/**
		 * @description An attempt to send one email
		 * @param request The operation's request
		 * @param email The email being sent
		 */
		private Attempt(Emails.Request request, Messaging.Email email) {
			this(request);
			this.email = email;
		}

		/**
		 * @description An attempt to send one draft
		 * @param request The operation's request
		 * @param emailMessageId The draft being sent
		 */
		private Attempt(Emails.Request request, Id emailMessageId) {
			this(request);
			this.emailMessageId = emailMessageId;
		}
	}

	/** @description Implement this to fail only some attempts, ex: by operation or recipient */
	global interface ConditionalFailure {
		/**
		 * @description Decides whether an attempt fails
		 * @param attempt The attempt, with its request, and its email or draft if it sends one
		 * @return The error to fail the attempt with, ex: from MockEmails.initError; null to let it succeed
		 */
		Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt);
	}

	/** @description The emails and drafts that sent, with lookups by recipient and by draft */
	global class EmailHistory {
		/** @description Each Messaging.Email that sent, in order */
		private final List<Messaging.Email> sentEmails;
		/** @description The emails that sent to each address, keyed in lowercase, by the recipients at send time */
		private final Map<String, List<Messaging.Email>> emailsByAddress;
		/** @description The emails that sent to each target object, by the recipients at send time */
		private final Map<Id, List<Messaging.Email>> emailsByTargetObjectId;
		/** @description Each draft's result, including failures, keyed by its EmailMessage Id */
		private final Map<Id, Emails.SendEmailResult> resultsByEmailMessageId;

		/** @description Private, since callers read the only one from MockEmails.SENT */
		private EmailHistory() {
			this.sentEmails = new List<Messaging.Email>{};
			this.emailsByAddress = new Map<String, List<Messaging.Email>>{};
			this.emailsByTargetObjectId = new Map<Id, List<Messaging.Email>>{};
			this.resultsByEmailMessageId = new Map<Id, Emails.SendEmailResult>{};
		}

		/**
		 * @description Gets every Messaging.Email that sent; drafts are in getEmailMessageResult instead
		 * @return The emails, in the order they sent
		 */
		global List<Messaging.Email> getAll() {
			return this.sentEmails;
		}

		/**
		 * @description Gets the result of a draft's send, including a failed one
		 * @param emailMessageId The draft's EmailMessage Id
		 * @return The result, or null if the draft was never sent
		 */
		global Emails.SendEmailResult getEmailMessageResult(Id emailMessageId) {
			return this.resultsByEmailMessageId?.get(emailMessageId);
		}

		/**
		 * @description Gets the emails that sent to an address in their To, Cc, or Bcc addresses, ignoring case
		 * @param address The address
		 * @return The emails, in the order they sent
		 */
		global List<Messaging.Email> getSentTo(String address) {
			String key = address?.toLowerCase();
			List<Messaging.Email> matches = this.emailsByAddress?.get(key) ?? new List<Messaging.Email>{};
			return matches?.clone();
		}

		/**
		 * @description Gets the emails that sent to a target object: a single email's, or one of a mass email's
		 * @param targetObjectId The contact, lead, or user
		 * @return The emails, in the order they sent
		 */
		global List<Messaging.Email> getSentTo(Id targetObjectId) {
			List<Messaging.Email> matches = this.emailsByTargetObjectId?.get(targetObjectId) ??
				new List<Messaging.Email>{};
			return matches?.clone();
		}

		/**
		 * @description Checks whether a draft sent
		 * @param emailMessageId The draft's EmailMessage Id
		 * @return True if the draft sent; false if it failed or was never sent
		 */
		global Boolean wasEmailMessageSent(Id emailMessageId) {
			return this.getEmailMessageResult(emailMessageId)?.isSuccess() == true;
		}

		/**
		 * @description Checks whether any email sent to an address in its To, Cc, or Bcc addresses, ignoring case
		 * @param address The address
		 * @return True if an email sent to the address
		 */
		global Boolean wasSentTo(String address) {
			return this.getSentTo(address)?.isEmpty() == false;
		}

		/**
		 * @description Checks whether any email sent to a target object
		 * @param targetObjectId The contact, lead, or user
		 * @return True if an email sent to the target object
		 */
		global Boolean wasSentTo(Id targetObjectId) {
			return this.getSentTo(targetObjectId)?.isEmpty() == false;
		}

		/** @description Clears every recorded email and draft */
		private void erase() {
			this.sentEmails?.clear();
			this.emailsByAddress?.clear();
			this.emailsByTargetObjectId?.clear();
			this.resultsByEmailMessageId?.clear();
		}

		/**
		 * @description Gets a single email's To, Cc, and Bcc addresses, in lowercase; a mass email has none
		 * @param email The email
		 * @return The addresses
		 */
		private Set<String> getAddresses(Messaging.Email email) {
			Set<String> addresses = new Set<String>{};
			if (email instanceof Messaging.SingleEmailMessage) {
				Messaging.SingleEmailMessage singleEmail = (Messaging.SingleEmailMessage) email;
				List<String> toAddresses = singleEmail?.getToAddresses();
				List<String> ccAddresses = singleEmail?.getCcAddresses();
				List<String> bccAddresses = singleEmail?.getBccAddresses();
				this.addLowercase(addresses, toAddresses);
				this.addLowercase(addresses, ccAddresses);
				this.addLowercase(addresses, bccAddresses);
			}
			return addresses;
		}

		/**
		 * @description Adds each address in lowercase, since the history ignores their case
		 * @param addresses The set to add to
		 * @param values The addresses to add, or null
		 */
		private void addLowercase(Set<String> addresses, List<String> values) {
			for (String value : values ?? new List<String>{}) {
				String address = value?.toLowerCase();
				addresses?.add(address);
			}
		}

		/**
		 * @description Adds a single email's target object, unless it's only used for merge fields, or missing
		 * @param targetObjectIds The set to add to
		 * @param singleEmail The email
		 */
		private void addRecipient(Set<Id> targetObjectIds, Messaging.SingleEmailMessage singleEmail) {
			Id targetObjectId = singleEmail?.getTargetObjectId();
			Boolean isRecipient = this.isTargetObjectRecipient(singleEmail);
			if (targetObjectId != null && isRecipient) {
				targetObjectIds?.add(targetObjectId);
			}
		}

		/**
		 * @description Checks setTreatTargetObjectAsRecipient, which has no getter, but is in the email's JSON
		 * @param singleEmail The email
		 * @return False if the target object is only used for merge fields
		 */
		private Boolean isTargetObjectRecipient(Messaging.SingleEmailMessage singleEmail) {
			String serializedEmail = JSON.serialize(singleEmail);
			Map<String, Object> fields = (Map<String, Object>) JSON.deserializeUntyped(serializedEmail);
			return fields?.get('treatTargetObjectAsRecipient') != false;
		}

		/**
		 * @description Gets a single email's target object, or a mass email's target objects
		 * @param email The email
		 * @return The target object Ids
		 */
		private Set<Id> getTargetObjectIds(Messaging.Email email) {
			Set<Id> targetObjectIds = new Set<Id>{};
			if (email instanceof Messaging.SingleEmailMessage) {
				Messaging.SingleEmailMessage singleEmail = (Messaging.SingleEmailMessage) email;
				this.addRecipient(targetObjectIds, singleEmail);
			} else if (email instanceof Messaging.MassEmailMessage) {
				Messaging.MassEmailMessage massEmail = (Messaging.MassEmailMessage) email;
				List<Id> massTargetObjectIds = massEmail?.getTargetObjectIds() ?? new List<Id>{};
				targetObjectIds?.addAll(massTargetObjectIds);
			}
			return targetObjectIds;
		}

		/**
		 * @description Records each email that sent, and each draft's result
		 * @param attempts Each attempt, in order
		 * @param results Each attempt's result, in the same order
		 */
		private void record(List<MockEmails.Attempt> attempts, List<Emails.SendEmailResult> results) {
			for (Integer index = 0; index < attempts?.size(); index++) {
				MockEmails.Attempt attempt = attempts?.get(index);
				Emails.SendEmailResult result = results?.get(index);
				this.record(attempt, result);
			}
		}

		/**
		 * @description Records an email if it sent, or a draft's result either way
		 * A draft that already sent keeps its result, since a failed retry doesn't unsend it
		 * @param attempt The attempt
		 * @param result The attempt's result
		 */
		private void record(MockEmails.Attempt attempt, Emails.SendEmailResult result) {
			if (attempt?.request?.operation == Emails.Operation.SEND_EMAIL_MESSAGE) {
				this.recordDraft(attempt?.emailMessageId, result);
			} else if (result?.isSuccess() == true) {
				this.recordEmail(attempt?.email);
			}
		}

		/**
		 * @description Records an email under the recipients it has now, since a test may change it after the send
		 * @param email The email that sent
		 */
		private void recordEmail(Messaging.Email email) {
			Set<String> addresses = this.getAddresses(email);
			Set<Id> targetObjectIds = this.getTargetObjectIds(email);
			this.sentEmails?.add(email);
			this.indexByAddress(email, addresses);
			this.indexByTargetObjectId(email, targetObjectIds);
		}

		/**
		 * @description Adds an email to the emails sent to each of its addresses
		 * @param email The email that sent
		 * @param addresses Its To, Cc, and Bcc addresses, in lowercase
		 */
		private void indexByAddress(Messaging.Email email, Set<String> addresses) {
			for (String address : addresses) {
				List<Messaging.Email> matches = this.emailsByAddress?.get(address) ?? new List<Messaging.Email>{};
				matches?.add(email);
				this.emailsByAddress?.put(address, matches);
			}
		}

		/**
		 * @description Adds an email to the emails sent to each of its target objects
		 * @param email The email that sent
		 * @param targetObjectIds Its target objects
		 */
		private void indexByTargetObjectId(Messaging.Email email, Set<Id> targetObjectIds) {
			for (Id targetObjectId : targetObjectIds) {
				List<Messaging.Email> matches = this.emailsByTargetObjectId?.get(targetObjectId) ??
					new List<Messaging.Email>{};
				matches?.add(email);
				this.emailsByTargetObjectId?.put(targetObjectId, matches);
			}
		}

		/**
		 * @description Records a draft's result, unless the draft already sent
		 * @param emailMessageId The draft's EmailMessage Id
		 * @param result The send's result
		 */
		private void recordDraft(Id emailMessageId, Emails.SendEmailResult result) {
			if (this.wasEmailMessageSent(emailMessageId) == false) {
				this.resultsByEmailMessageId?.put(emailMessageId, result);
			}
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Runs every ConditionalFailure in MockEmails.FAILURES against an attempt, until one fails it
	 * @param attempt The attempt
	 * @return The first error a failure returns, or null
	 */
	private static Messaging.SendEmailError checkFailures(MockEmails.Attempt attempt) {
		Messaging.SendEmailError error;
		Iterator<MockEmails.ConditionalFailure> failures = MockEmails.FAILURES?.iterator();
		while (error == null && failures?.hasNext() == true) {
			MockEmails.ConditionalFailure failure = failures?.next();
			error = failure?.checkFailure(attempt);
		}
		return error;
	}

	/** @description Fails every attempt, for MockEmails.shouldFail() */
	private class BaseFailure implements MockEmails.ConditionalFailure {
		/**
		 * @description Fails the attempt
		 * @param attempt The attempt (unused)
		 * @return An UNKNOWN_EXCEPTION error
		 */
		public Messaging.SendEmailError checkFailure(MockEmails.Attempt attempt) {
			return MockEmails.initError(System.StatusCode.UNKNOWN_EXCEPTION, 'Failed by MockEmails.shouldFail()');
		}
	}

	/** @description A body's mock result: the body unmerged, or the error that failed the render */
	private class RenderEmailTemplateBodyResult extends Emails.RenderEmailTemplateBodyResult {
		/**
		 * @description A body that merged, unchanged, since the mock doesn't read merge fields
		 * @param body The body
		 */
		private RenderEmailTemplateBodyResult(String body) {
			super(null);
			this.mergedBody = body;
		}

		/**
		 * @description A body that failed with the render
		 * @param error The error that failed the render
		 */
		private RenderEmailTemplateBodyResult(Messaging.SendEmailError error) {
			super(null);
			Emails.RenderEmailTemplateError renderError = new MockEmails.RenderEmailTemplateError(error);
			this.errors = new List<Emails.RenderEmailTemplateError>{ renderError };
		}
	}

	/** @description A mock merge error, with the code and message of the error that failed the render */
	private class RenderEmailTemplateError extends Emails.RenderEmailTemplateError {
		/**
		 * @description Copies the code and message of the error that failed the render
		 * @param error The error that failed the render
		 */
		private RenderEmailTemplateError(Messaging.SendEmailError error) {
			super(null);
			this.message = error?.getMessage();
			this.statusCode = error?.getStatusCode();
		}
	}

	/** @description Simulates each email operation, with the platform's results and exceptions */
	private class Request extends Emails.Request {
		/**
		 * @description Private, since only MockEmails.initRequest builds one
		 * @param operation The operation to simulate
		 */
		private Request(Emails.Operation operation) {
			super(operation);
		}

		/**
		 * @description Echoes each body unmerged, or fails every body if the call's attempt fails
		 * @return One result per body, in the same order as the bodies
		 */
		protected override List<Emails.RenderEmailTemplateBodyResult> renderEmailTemplate() {
			this.checkBodyCount();
			Messaging.SendEmailError error = this.checkCallFailure();
			List<Emails.RenderEmailTemplateBodyResult> results = new List<Emails.RenderEmailTemplateBodyResult>{};
			for (String body : this.bodies) {
				Emails.RenderEmailTemplateBodyResult result = (error != null)
					? new MockEmails.RenderEmailTemplateBodyResult(error)
					: new MockEmails.RenderEmailTemplateBodyResult(body);
				results?.add(result);
			}
			return results;
		}

		/**
		 * @description Builds an email with the template and merge record Ids, and no subject or body
		 * @return The email
		 * @throws System.EmailTemplateRenderException If the attempt fails
		 */
		protected override Messaging.SingleEmailMessage renderStoredEmailTemplate() {
			this.checkTemplateId();
			this.checkMergeId('whoId', this.whoId);
			this.checkMergeId('whatId', this.whatId);
			this.checkRenderFailure();
			Id templateId = this.templateId;
			Id whatId = this.whatId;
			Id whoId = this.whoId;
			Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
			email.setTargetObjectId(whoId);
			email.setTemplateId(templateId);
			email.setWhatId(whatId);
			return email;
		}

		/**
		 * @description Does nothing, unless the attempt fails
		 * @throws System.HandledException If the attempt fails
		 */
		protected override void reserveMassEmailCapacity() {
			this.checkReserveFailure();
		}

		/**
		 * @description Does nothing, unless the attempt fails
		 * @throws System.HandledException If the attempt fails
		 */
		protected override void reserveSingleEmailCapacity() {
			this.checkReserveFailure();
		}

		/**
		 * @description Sends each email that no failure fails, and records it in MockEmails.SENT
		 * @return One result per email, in the same order as the emails
		 * @throws System.IllegalArgumentException If the list is null
		 * @throws System.EmailException If allOrNothing is true and any email fails
		 */
		protected override List<Emails.SendEmailResult> sendEmail() {
			this.checkList(this.emails);
			List<MockEmails.Attempt> attempts = new List<MockEmails.Attempt>{};
			for (Emails.Message message : this.emails) {
				Messaging.Email email = message?.toMessagingType();
				MockEmails.Attempt attempt = new MockEmails.Attempt(this, email);
				attempts?.add(attempt);
			}
			return this.send(attempts, 'SendEmail');
		}

		/**
		 * @description Sends each draft that no failure fails, and records each result in MockEmails.SENT
		 * @return One result per draft, in the same order as the Ids
		 * @throws System.IllegalArgumentException If the list is null
		 * @throws System.EmailException If allOrNothing is true and any draft fails
		 */
		protected override List<Emails.SendEmailResult> sendEmailMessage() {
			this.checkList(this.emailMessageIds);
			List<MockEmails.Attempt> attempts = new List<MockEmails.Attempt>{};
			for (Id emailMessageId : this.emailMessageIds) {
				MockEmails.Attempt attempt = new MockEmails.Attempt(this, emailMessageId);
				attempts?.add(attempt);
			}
			return this.send(attempts, 'SendEmailMessage');
		}

		/**
		 * @description Throws what the platform throws for more bodies than one render takes
		 * @throws System.EmailTemplateRenderException If there are more than 10 bodies
		 */
		private void checkBodyCount() {
			if (this.bodies?.size() > MockEmails.MAX_BODIES) {
				System.EmailTemplateRenderException error = new System.EmailTemplateRenderException(
					MockEmails.TOO_MANY_BODIES_MESSAGE
				);
				throw error;
			}
		}

		/**
		 * @description Throws what the platform throws for a merge record Id that isn't an Id; null is allowed
		 * @param parameterName whoId or whatId, for the message
		 * @param value The merge record Id
		 * @throws System.EmailTemplateRenderException If the value is not null and not an Id, ex: blank
		 */
		private void checkMergeId(String parameterName, String value) {
			Object mergeId = value;
			if (value != null && (mergeId instanceof Id) == false) {
				String message = 'INVALID_ID_FIELD: The supplied ' + parameterName + ' is not a valid ID: ' + value;
				System.EmailTemplateRenderException renderError = new System.EmailTemplateRenderException(message);
				throw renderError;
			}
		}

		/**
		 * @description Throws what the platform throws for a template Id that isn't an EmailTemplate's, ex: null
		 * @throws System.EmailTemplateRenderException If the template Id isn't an EmailTemplate Id
		 */
		private void checkTemplateId() {
			Object templateId = this.templateId;
			Boolean isTemplateId =
				templateId instanceof Id && ((Id) templateId).getSObjectType() == EmailTemplate.SObjectType;
			if (isTemplateId == false) {
				String message =
					'INVALID_ID_FIELD: The supplied templateId is not a valid EmailTemplate ID: ' + templateId;
				System.EmailTemplateRenderException renderError = new System.EmailTemplateRenderException(message);
				throw renderError;
			}
		}

		/**
		 * @description Runs the failures against the call's one attempt, for operations that don't send
		 * @return The first error a failure returns, or null
		 */
		private Messaging.SendEmailError checkCallFailure() {
			MockEmails.Attempt attempt = new MockEmails.Attempt(this);
			return MockEmails.checkFailures(attempt);
		}

		/**
		 * @description Throws for a null list, as the platform does before it sends
		 * @param items The emails or drafts
		 * @throws System.IllegalArgumentException If the list is null
		 */
		private void checkList(List<Object> items) {
			if (items == null) {
				System.IllegalArgumentException error = new System.IllegalArgumentException(
					MockEmails.NULL_LIST_MESSAGE
				);
				throw error;
			}
		}

		/**
		 * @description Throws the exception the platform throws when an all or nothing send fails
		 * Ex: "SendEmail failed. First exception on row 0; first error: NO_SINGLE_MAIL_PERMISSION, ...: []"
		 * @param error The attempt's error, or null
		 * @param row The attempt's index
		 * @param methodName SendEmail or SendEmailMessage
		 * @throws System.EmailException If allOrNothing is true and the attempt failed
		 */
		private void checkAllOrNothing(Messaging.SendEmailError error, Integer row, String methodName) {
			if (this.allOrNothing == true && error != null) {
				List<String> fields = error?.getFields() ?? new List<String>{};
				String joinedFields = String.join(fields, ', ');
				String message =
					methodName +
					' failed. First exception on row ' +
					row +
					'; first error: ' +
					error?.getStatusCode() +
					', ' +
					error?.getMessage() +
					': [' +
					joinedFields +
					']';
				System.EmailException sendError = new System.EmailException(message);
				throw sendError;
			}
		}

		/**
		 * @description Throws the exception the platform throws when a stored template fails to render
		 * @throws System.EmailTemplateRenderException If the attempt fails, ex: "UNKNOWN_EXCEPTION: ..."
		 */
		private void checkRenderFailure() {
			Messaging.SendEmailError error = this.checkCallFailure();
			if (error != null) {
				String message = error?.getStatusCode() + ': ' + error?.getMessage();
				System.EmailTemplateRenderException renderError = new System.EmailTemplateRenderException(message);
				throw renderError;
			}
		}

		/**
		 * @description Throws the exception the platform throws when a reserve would exceed the daily limit
		 * The platform's other reserve exception, System.NoAccessException, can't be thrown from Apex
		 * @throws System.HandledException If the attempt fails
		 */
		private void checkReserveFailure() {
			Messaging.SendEmailError error = this.checkCallFailure();
			if (error != null) {
				System.HandledException reserveError = new System.HandledException(MockEmails.DAILY_LIMIT_MESSAGE);
				throw reserveError;
			}
		}

		/**
		 * @description Builds each attempt's result, then records them, unless an all or nothing send fails
		 * @param attempts Each email's or draft's attempt
		 * @param methodName SendEmail or SendEmailMessage, for the exception's message
		 * @return One result per attempt, in the same order
		 * @throws System.EmailException If allOrNothing is true and any attempt fails, in which case none record
		 */
		private List<Emails.SendEmailResult> send(List<MockEmails.Attempt> attempts, String methodName) {
			List<Emails.SendEmailResult> results = new List<Emails.SendEmailResult>{};
			for (MockEmails.Attempt attempt : attempts) {
				Messaging.SendEmailError error = MockEmails.checkFailures(attempt);
				Integer row = results?.size();
				this.checkAllOrNothing(error, row, methodName);
				Emails.SendEmailResult result = new MockEmails.SendEmailResult(error);
				results?.add(result);
			}
			MockEmails.SENT?.record(attempts, results);
			return results;
		}
	}

	/** @description An email's or draft's mock result, failed by an error or successful without one */
	private class SendEmailResult extends Emails.SendEmailResult {
		/**
		 * @description Fails with the error, or succeeds without one
		 * @param error The error that failed the email, or null
		 */
		private SendEmailResult(Messaging.SendEmailError error) {
			super(null);
			this.errors = (error != null)
				? new List<Messaging.SendEmailError>{ error }
				: new List<Messaging.SendEmailError>{};
		}
	}
}
