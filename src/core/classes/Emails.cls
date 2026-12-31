/**
 * @description Sends, renders, and parses email with System.Messaging, so tests can mock it with MockEmails
 * Named Emails, since a class named Messaging would hide System.Messaging
 */
global inherited sharing virtual class Emails {
	// **** CONSTANTS **** //
	/** @description The most characters of a body that Emails.Message summarizes */
	private static final Integer MAX_BODY_LENGTH = 255;
	/** @description The most drafts one Messaging.sendEmailMessage call takes */
	private static final Integer MAX_DRAFTS_PER_SEND = 10;

	// **** PUBLIC **** //
	/**
	 * @description Takes the factory, which only DatabaseLayer has, so callers go through DatabaseLayer.Emails
	 * @param factory The DatabaseLayer factory instance
	 */
	public Emails(DatabaseLayer factory) {
	}

	/**
	 * @description Mirrors Messaging.extractInboundEmail(source, includeForwardedAttachments)
	 * It parses in memory and spends no limits, so it isn't an operation, and plugins and mocks don't see it
	 * @param source An attachment whose mimeTypeSubType is message/rfc822
	 * @param includeForwardedAttachments Whether to include the attachments of forwarded emails
	 * @return The parsed email
	 */
	global Messaging.InboundEmail extractInboundEmail(
		Messaging.InboundEmail.BinaryAttachment source,
		Boolean includeForwardedAttachments
	) {
		return Messaging.extractInboundEmail(source, includeForwardedAttachments);
	}

	/**
	 * @description Mirrors Messaging.extractInboundEmail(source, includeForwardedAttachments)
	 * It parses in memory and spends no limits, so it isn't an operation, and plugins and mocks don't see it
	 * @param source A raw email, in RFC 822 format
	 * @param includeForwardedAttachments Whether to include the attachments of forwarded emails
	 * @return The parsed email
	 */
	global Messaging.InboundEmail extractInboundEmail(Blob source, Boolean includeForwardedAttachments) {
		return Messaging.extractInboundEmail(source, includeForwardedAttachments);
	}

	/**
	 * @description Mirrors Messaging.renderEmailTemplate(whoId, whatId, bodies)
	 * Spends one SOQL query per body
	 * @param whoId The contact, lead, or user whose merge fields to use
	 * @param whatId The record whose merge fields to use, ex: an account
	 * @param bodies The texts to merge, at most 10
	 * @return One result per body, in the same order as the bodies
	 * @throws DatabaseLayer.LimitException When the bodies would exceed the SOQL query limit
	 */
	global List<Emails.RenderEmailTemplateBodyResult> renderEmailTemplate(
		String whoId,
		String whatId,
		List<String> bodies
	) {
		Emails.Request request = this.initRequest(Emails.Operation.RENDER_EMAIL_TEMPLATE);
		request.bodies = bodies;
		request.whatId = whatId;
		request.whoId = whoId;
		return (List<Emails.RenderEmailTemplateBodyResult>) request?.process();
	}

	/**
	 * @description Renders one body, like renderEmailTemplate(whoId, whatId, bodies)
	 * Spends one SOQL query
	 * @param whoId The contact, lead, or user whose merge fields to use
	 * @param whatId The record whose merge fields to use, ex: an account
	 * @param body The text to merge
	 * @return The result for the body
	 * @throws DatabaseLayer.LimitException When the body would exceed the SOQL query limit
	 */
	global Emails.RenderEmailTemplateBodyResult renderEmailTemplate(String whoId, String whatId, String body) {
		List<String> bodies = new List<String>{ body };
		return this.renderEmailTemplate(whoId, whatId, bodies)?.get(0);
	}

	/**
	 * @description Mirrors Messaging.renderStoredEmailTemplate(templateId, whoId, whatId)
	 * Spends one SOQL query
	 * @param templateId The email template to render
	 * @param whoId The contact, lead, or user whose merge fields to use
	 * @param whatId The record whose merge fields to use, ex: an account
	 * @return The rendered email
	 * @throws DatabaseLayer.LimitException When the render would exceed the SOQL query limit
	 */
	global Messaging.SingleEmailMessage renderStoredEmailTemplate(String templateId, String whoId, String whatId) {
		return this.renderStoredEmailTemplate(templateId, whoId, whatId, null);
	}

	/**
	 * @description Mirrors Messaging.renderStoredEmailTemplate(templateId, whoId, whatId, attachmentRetrievalOption)
	 * Spends one SOQL query
	 * @param templateId The email template to render
	 * @param whoId The contact, lead, or user whose merge fields to use
	 * @param whatId The record whose merge fields to use, ex: an account
	 * @param attachmentRetrievalOption Whether to include the template's attachments, and their content
	 * @return The rendered email
	 * @throws DatabaseLayer.LimitException When the render would exceed the SOQL query limit
	 */
	global Messaging.SingleEmailMessage renderStoredEmailTemplate(
		String templateId,
		String whoId,
		String whatId,
		Messaging.AttachmentRetrievalOption attachmentRetrievalOption
	) {
		return this.renderStoredEmailTemplate(templateId, whoId, whatId, attachmentRetrievalOption, null);
	}

	/**
	 * @description Mirrors Messaging.renderStoredEmailTemplate with every option
	 * Spends one SOQL query
	 * @param templateId The email template to render
	 * @param whoId The contact, lead, or user whose merge fields to use
	 * @param whatId The record whose merge fields to use, ex: an account
	 * @param attachmentRetrievalOption Whether to include the template's attachments, and their content
	 * @param updateEmailTemplateUsage Whether a successful render updates the template's usage
	 * @return The rendered email
	 * @throws DatabaseLayer.LimitException When the render would exceed the SOQL query limit
	 */
	global Messaging.SingleEmailMessage renderStoredEmailTemplate(
		String templateId,
		String whoId,
		String whatId,
		Messaging.AttachmentRetrievalOption attachmentRetrievalOption,
		Boolean updateEmailTemplateUsage
	) {
		Emails.Request request = this.initRequest(Emails.Operation.RENDER_STORED_EMAIL_TEMPLATE);
		request.attachmentRetrievalOption = attachmentRetrievalOption;
		request.templateId = templateId;
		request.updateEmailTemplateUsage = updateEmailTemplateUsage;
		request.whatId = whatId;
		request.whoId = whoId;
		return (Messaging.SingleEmailMessage) request?.process();
	}

	/**
	 * @description Mirrors Messaging.reserveMassEmailCapacity(amountReserved)
	 * @param amountReserved The number of addresses to reserve capacity for
	 */
	global void reserveMassEmailCapacity(Integer amountReserved) {
		this.reserveCapacity(Emails.Operation.RESERVE_MASS_EMAIL_CAPACITY, amountReserved);
	}

	/**
	 * @description Mirrors Messaging.reserveSingleEmailCapacity(amountReserved)
	 * @param amountReserved The number of addresses to reserve capacity for
	 */
	global void reserveSingleEmailCapacity(Integer amountReserved) {
		this.reserveCapacity(Emails.Operation.RESERVE_SINGLE_EMAIL_CAPACITY, amountReserved);
	}

	/**
	 * @description Mirrors Messaging.sendEmail(emails), which is all or nothing
	 * @param emails The single and mass emails to send
	 * @return One result per email, in the same order as the emails
	 * @throws System.EmailException When any email fails, in which case none send
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global List<Emails.SendEmailResult> sendEmail(List<Messaging.Email> emails) {
		return this.sendEmail(emails, true);
	}

	/**
	 * @description Mirrors Messaging.sendEmail(emails, allOrNothing)
	 * @param emails The single and mass emails to send
	 * @param allOrNothing Whether one failure fails, and sends, none of the emails
	 * @return One result per email, in the same order as the emails
	 * @throws System.EmailException When allOrNothing is true and any email fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global List<Emails.SendEmailResult> sendEmail(List<Messaging.Email> emails, Boolean allOrNothing) {
		// Unqualified, since Apex ignores case, so the emails parameter hides the Emails class
		Emails.Request request = this.initRequest(Operation.SEND_EMAIL);
		request.allOrNothing = allOrNothing;
		request.emails = this.wrapEmails(emails);
		return (List<Emails.SendEmailResult>) request?.process();
	}

	/**
	 * @description Sends one email, like sendEmail(emails), which is all or nothing
	 * @param email The single or mass email to send
	 * @return The result for the email
	 * @throws System.EmailException When the email fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global Emails.SendEmailResult sendEmail(Messaging.Email email) {
		return this.sendEmail(email, true);
	}

	/**
	 * @description Sends one email, like sendEmail(emails, allOrNothing)
	 * @param email The single or mass email to send
	 * @param allOrNothing Whether a failure throws, instead of returning in the result
	 * @return The result for the email
	 * @throws System.EmailException When allOrNothing is true and the email fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global Emails.SendEmailResult sendEmail(Messaging.Email email, Boolean allOrNothing) {
		List<Messaging.Email> emails = new List<Messaging.Email>{ email };
		return this.sendEmail(emails, allOrNothing)?.get(0);
	}

	/**
	 * @description Mirrors Messaging.sendEmailMessage(draftIds), which is all or nothing
	 * Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
	 * @param draftIds The draft EmailMessage records to send
	 * @return One result per draft, in the same order as the Ids
	 * @throws System.EmailException When any draft fails, in which case none send
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global List<Emails.SendEmailResult> sendDraftEmail(List<Id> draftIds) {
		return this.sendDraftEmail(draftIds, true);
	}

	/**
	 * @description Mirrors Messaging.sendEmailMessage(draftIds, allOrNothing)
	 * The docs say allOrNothing is ignored, but the platform honors it
	 * Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
	 * @param draftIds The draft EmailMessage records to send
	 * @param allOrNothing Whether one failure fails, and sends, none of the drafts
	 * @return One result per draft, in the same order as the Ids
	 * @throws System.EmailException When allOrNothing is true and any draft fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global List<Emails.SendEmailResult> sendDraftEmail(List<Id> draftIds, Boolean allOrNothing) {
		Emails.Request request = this.initRequest(Emails.Operation.SEND_DRAFT_EMAIL);
		request.allOrNothing = allOrNothing;
		request.draftIds = draftIds;
		return (List<Emails.SendEmailResult>) request?.process();
	}

	/**
	 * @description Sends one draft, like sendDraftEmail(draftIds), which is all or nothing
	 * Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
	 * @param draftId The draft EmailMessage record to send
	 * @return The result for the draft
	 * @throws System.EmailException When the draft fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global Emails.SendEmailResult sendDraftEmail(Id draftId) {
		return this.sendDraftEmail(draftId, true);
	}

	/**
	 * @description Sends one draft, like sendDraftEmail(draftIds, allOrNothing)
	 * Without Draft Emails, Messaging.sendEmailMessage throws an uncatchable System.UnexpectedException
	 * @param draftId The draft EmailMessage record to send
	 * @param allOrNothing Whether a failure throws, instead of returning in the result
	 * @return The result for the draft
	 * @throws System.EmailException When allOrNothing is true and the draft fails
	 * @throws DatabaseLayer.LimitException When the send would exceed the email invocation limit
	 */
	global Emails.SendEmailResult sendDraftEmail(Id draftId, Boolean allOrNothing) {
		List<Id> draftIds = new List<Id>{ draftId };
		return this.sendDraftEmail(draftIds, allOrNothing)?.get(0);
	}

	/**
	 * @description Virtual hook for MockEmails to simulate each operation
	 * @param operation The operation to run
	 * @return A request for the operation
	 */
	protected virtual Emails.Request initRequest(Emails.Operation operation) {
		return new Emails.Request(operation);
	}

	// **** PRIVATE **** //
	/**
	 * @description How much of each limit an operation spends: a send spends an email invocation, and a render queries
	 * Static, since inside Emails.Request its emails and operation properties hide the Emails class and Operation enum
	 * @param operation The operation
	 * @param numBodies The number of bodies a render merges
	 * @return The costs, or nothing for a reserve
	 */
	private static Map<DatabaseLayerLimits.GovernorLimit, Integer> getOperationCosts(
		Emails.Operation operation,
		Integer numBodies
	) {
		Boolean isSend = operation == Emails.Operation.SEND_EMAIL || operation == Emails.Operation.SEND_DRAFT_EMAIL;
		if (isSend == true) {
			return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{ DatabaseLayer.Limits.EMAIL_INVOCATIONS => 1 };
		} else if (operation == Emails.Operation.RENDER_EMAIL_TEMPLATE) {
			return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{ DatabaseLayer.Limits.QUERIES => numBodies };
		} else if (operation == Emails.Operation.RENDER_STORED_EMAIL_TEMPLATE) {
			return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{ DatabaseLayer.Limits.QUERIES => 1 };
		} else {
			return new Map<DatabaseLayerLimits.GovernorLimit, Integer>{};
		}
	}

	/**
	 * @description Wraps each email to send
	 * @param emails The single and mass emails
	 * @return The wrapped emails, in the same order; null if the list is, so the send throws its null list exception
	 */
	private List<Emails.Message> wrapEmails(List<Messaging.Email> emails) {
		List<Emails.Message> messages = new List<Emails.Message>{};
		for (Messaging.Email email : emails ?? new List<Messaging.Email>{}) {
			Emails.Message message = new Emails.Message(email);
			messages?.add(message);
		}
		return (emails != null) ? messages : null;
	}

	/**
	 * @description Runs a reserve operation
	 * @param operation RESERVE_MASS_EMAIL_CAPACITY or RESERVE_SINGLE_EMAIL_CAPACITY
	 * @param amountReserved The number of addresses to reserve capacity for
	 */
	private void reserveCapacity(Emails.Operation operation, Integer amountReserved) {
		Emails.Request request = this.initRequest(operation);
		request.amountReserved = amountReserved;
		request?.process();
	}

	// **** INNER TYPES **** //
	/** @description One email in a send, whose summary serializes without its bodies or attachments, ex: in logs */
	global class Message {
		/** @description The wrapped email; transient, so serializing a request leaves out its bodies and attachments */
		private transient Messaging.Email email;
		/** @description The start of the plain text body, or else the HTML body; null for a mass email */
		global String abbreviatedBody {
			get {
				String body = this.getSingleEmail()?.getPlainTextBody() ?? this.getSingleEmail()?.getHtmlBody();
				return body?.abbreviate(Emails.MAX_BODY_LENGTH);
			}
		}
		/** @description The Bcc addresses; null for a mass email */
		global List<String> bccAddresses {
			get {
				return this.getSingleEmail()?.getBccAddresses();
			}
		}
		/** @description The Cc addresses; null for a mass email */
		global List<String> ccAddresses {
			get {
				return this.getSingleEmail()?.getCcAddresses();
			}
		}
		/** @description The number of file and entity attachments; null for a mass email */
		global Integer numAttachments {
			get {
				return (this.getSingleEmail() != null) ? this.countAttachments() : null;
			}
		}
		/** @description The subject; null for a mass email */
		global String subject {
			get {
				return this.getSingleEmail()?.getSubject();
			}
		}
		/** @description A single email's target object, or a mass email's target objects; null if there are none */
		global List<Id> targetObjectIds {
			get {
				return this.getMassEmail()?.getTargetObjectIds() ?? this.listTargetObjectId();
			}
		}
		/** @description The email template */
		global Id templateId {
			get {
				return this.getSingleEmail()?.getTemplateId() ?? this.getMassEmail()?.getTemplateId();
			}
		}
		/** @description The To addresses; null for a mass email */
		global List<String> toAddresses {
			get {
				return this.getSingleEmail()?.getToAddresses();
			}
		}
		/** @description The record whose merge fields the email uses; null for a mass email */
		global Id whatId {
			get {
				return this.getSingleEmail()?.getWhatId();
			}
		}

		/**
		 * @description Wraps an email; built by Emails.sendEmail, and by DatabaseLayerLogger to log a rendered email
		 * @param email The single or mass email
		 */
		public Message(Messaging.Email email) {
			this.email = email;
		}

		/**
		 * @description Unwraps the email, ex: for a plugin or MockEmails; null once the message is deserialized
		 * @return The wrapped Messaging.Email
		 */
		global Messaging.Email toMessagingType() {
			return this.email;
		}

		/**
		 * @description Gets the wrapped email, if it's a mass email
		 * @return The mass email, or null
		 */
		private Messaging.MassEmailMessage getMassEmail() {
			return (this.email instanceof Messaging.MassEmailMessage) ? (Messaging.MassEmailMessage) this.email : null;
		}

		/**
		 * @description Gets the wrapped email, if it's a single email
		 * @return The single email, or null
		 */
		private Messaging.SingleEmailMessage getSingleEmail() {
			return (this.email instanceof Messaging.SingleEmailMessage)
				? (Messaging.SingleEmailMessage) this.email
				: null;
		}

		/**
		 * @description Counts a single email's file and entity attachments
		 * @return The number of attachments
		 */
		private Integer countAttachments() {
			Integer numFiles = this.getSingleEmail()?.getFileAttachments()?.size() ?? 0;
			Integer numEntities = this.getSingleEmail()?.getEntityAttachments()?.size() ?? 0;
			return numFiles + numEntities;
		}

		/**
		 * @description Lists a single email's target object
		 * @return The target object in a list, or null if there is none
		 */
		private List<Id> listTargetObjectId() {
			Id targetObjectId = this.getSingleEmail()?.getTargetObjectId();
			return (targetObjectId != null) ? new List<Id>{ targetObjectId } : null;
		}
	}

	/** @description The Messaging operations a request runs, which plugins and mocks see */
	global enum Operation {
		RENDER_EMAIL_TEMPLATE,
		RENDER_STORED_EMAIL_TEMPLATE,
		RESERVE_MASS_EMAIL_CAPACITY,
		RESERVE_SINGLE_EMAIL_CAPACITY,
		SEND_EMAIL,
		SEND_DRAFT_EMAIL
	}

	/** @description Plugin hooks that run before, after, and on failure of each email operation */
	global interface PreAndPostProcessor {
		/**
		 * @description Called before running an email operation
		 * @param request The email request to be processed
		 */
		void processPreEmail(Emails.Request request);
		/**
		 * @description Called after successfully running an email operation
		 * @param request The email request that was processed
		 * @param results The operation's results, or null for a reserve
		 */
		void processPostEmail(Emails.Request request, Object results);
		/**
		 * @description Called when an email operation throws
		 * @param request The email request that failed
		 * @param error The exception that was thrown
		 */
		void processEmailError(Emails.Request request, Exception error);
	}

	/** @description Wraps Messaging.RenderEmailTemplateBodyResult, one body's result, which tests can't build */
	global virtual class RenderEmailTemplateBodyResult {
		/** @description The wrapped Messaging result, or null for a mock */
		private transient Messaging.RenderEmailTemplateBodyResult nativeResult;
		/** @description The start of the merged body, which serializes in its place, ex: in logs */
		global String abbreviatedBody {
			get {
				return this.mergedBody?.abbreviate(Emails.MAX_BODY_LENGTH);
			}
		}
		/** @description The body's merge errors; null when it merged */
		global List<Emails.RenderEmailTemplateError> errors { get; protected set; }
		/** @description The body, with its merge fields replaced; transient, so serializing the result leaves it out */
		global transient String mergedBody { get; protected set; }
		/** @description Whether the body merged */
		global Boolean success {
			get {
				return this.nativeResult?.getSuccess() ?? this.errors?.isEmpty() != false;
			}
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the properties themselves
		 * Copies the native values, since the native result is transient, ex: lost from a Visualforce view state
		 * @param nativeResult The native Messaging result
		 */
		protected RenderEmailTemplateBodyResult(Messaging.RenderEmailTemplateBodyResult nativeResult) {
			this.nativeResult = nativeResult;
			this.errors = this.wrapErrors();
			this.mergedBody = nativeResult?.getMergedBody();
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateBodyResult.getErrors()
		 * @return The body's merge errors; null when it merged
		 */
		global List<Emails.RenderEmailTemplateError> getErrors() {
			return this.errors;
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateBodyResult.getMergedBody()
		 * @return The body, with its merge fields replaced
		 */
		global String getMergedBody() {
			return this.mergedBody;
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateBodyResult.getSuccess()
		 * @return Whether the body merged
		 */
		global Boolean getSuccess() {
			return this.success;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Messaging type; null for a mock
		 * @return The wrapped Messaging.RenderEmailTemplateBodyResult
		 */
		global Messaging.RenderEmailTemplateBodyResult toMessagingType() {
			return this.nativeResult;
		}

		/**
		 * @description Wraps the native result's errors
		 * @return The wrapped errors, or null when the native result has none, as Messaging returns
		 */
		private List<Emails.RenderEmailTemplateError> wrapErrors() {
			List<Messaging.RenderEmailTemplateError> nativeErrors = this.nativeResult?.getErrors();
			return (nativeErrors != null) ? this.wrapEach(nativeErrors) : null;
		}

		/**
		 * @description Wraps each native error
		 * @param nativeErrors The native Messaging errors
		 * @return The wrapped errors, in the same order
		 */
		private List<Emails.RenderEmailTemplateError> wrapEach(List<Messaging.RenderEmailTemplateError> nativeErrors) {
			List<Emails.RenderEmailTemplateError> wrappers = new List<Emails.RenderEmailTemplateError>{};
			for (Messaging.RenderEmailTemplateError nativeError : nativeErrors) {
				Emails.RenderEmailTemplateError wrapper = new Emails.RenderEmailTemplateError(nativeError);
				wrappers?.add(wrapper);
			}
			return wrappers;
		}
	}

	/** @description Wraps Messaging.RenderEmailTemplateError, one merge error in a body, which tests can't build */
	global virtual class RenderEmailTemplateError {
		/** @description The wrapped Messaging error, or null for a mock */
		private transient Messaging.RenderEmailTemplateError nativeError;
		/** @description The merge field that failed, ex: Contact.Bogus__c */
		global String fieldName { get; protected set; }
		/** @description What went wrong */
		global String message { get; protected set; }
		/** @description Where the failed merge field starts in the body */
		global Integer offset { get; protected set; }
		/** @description The error's code, ex: EMAIL_TEMPLATE_MERGEFIELD_ERROR */
		global System.StatusCode statusCode { get; protected set; }

		/**
		 * @description Wraps a native error; mocks pass null and set the properties themselves
		 * Copies the native values, since the native error is transient, ex: lost from a Visualforce view state
		 * @param nativeError The native Messaging error
		 */
		protected RenderEmailTemplateError(Messaging.RenderEmailTemplateError nativeError) {
			this.nativeError = nativeError;
			this.fieldName = nativeError?.getFieldName();
			this.message = nativeError?.getMessage();
			this.offset = nativeError?.getOffset();
			this.statusCode = nativeError?.getStatusCode();
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateError.getFieldName()
		 * @return The merge field that failed
		 */
		global String getFieldName() {
			return this.fieldName;
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateError.getMessage()
		 * @return What went wrong
		 */
		global String getMessage() {
			return this.message;
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateError.getOffset()
		 * @return Where the failed merge field starts in the body
		 */
		global Integer getOffset() {
			return this.offset;
		}

		/**
		 * @description Mirrors Messaging.RenderEmailTemplateError.getStatusCode()
		 * @return The error's code
		 */
		global System.StatusCode getStatusCode() {
			return this.statusCode;
		}

		/**
		 * @description Unwraps the native error, for code that needs the Messaging type; null for a mock
		 * @return The wrapped Messaging.RenderEmailTemplateError
		 */
		global Messaging.RenderEmailTemplateError toMessagingType() {
			return this.nativeError;
		}
	}

	/** @description One Messaging operation, with its parameters and the logic that runs it */
	global inherited sharing virtual class Request {
		/** @description The operation to run */
		global Emails.Operation operation { get; protected set; }
		/** @description Whether one failure fails, and sends, none of the emails; sends only */
		global Boolean allOrNothing { get; protected set; }
		/** @description The number of addresses to reserve capacity for; reserves only */
		global Integer amountReserved { get; protected set; }
		/** @description Whether to include the template's attachments; renderStoredEmailTemplate only, or null */
		global Messaging.AttachmentRetrievalOption attachmentRetrievalOption { get; protected set; }
		/** @description The texts to merge; renderEmailTemplate only */
		global List<String> bodies { get; protected set; }
		/** @description The draft EmailMessage records to send; sendDraftEmail only */
		global List<Id> draftIds { get; protected set; }
		/** @description The single and mass emails to send, each wrapped so logs leave out its bodies; sendEmail only */
		global List<Emails.Message> emails { get; protected set; }
		/** @description The email template to render; renderStoredEmailTemplate only */
		global String templateId { get; protected set; }
		/** @description Whether a render updates the template's usage; renderStoredEmailTemplate only, or null */
		global Boolean updateEmailTemplateUsage { get; protected set; }
		/** @description The record whose merge fields to use; renders only */
		global String whatId { get; protected set; }
		/** @description The contact, lead, or user whose merge fields to use; renders only */
		global String whoId { get; protected set; }

		/**
		 * @description Holds the operation until process runs; MockEmails extends it
		 * @param operation The operation to run
		 */
		protected Request(Emails.Operation operation) {
			this.operation = operation;
		}

		/**
		 * @description Runs the operation between the pre and post email plugins; the error plugin sees any failure
		 * @return The operation's results, or null for a reserve
		 * @throws DatabaseLayer.LimitException When the operation would exceed a limit
		 */
		protected Object process() {
			try {
				DatabaseLayer.Plugins.Emails?.processPreEmail(this);
				this.checkLimits();
				Object results = this.runOperation();
				DatabaseLayer.Plugins.Emails?.processPostEmail(this, results);
				return results;
			} catch (Exception error) {
				DatabaseLayer.Plugins.Emails?.processEmailError(this, error);
				throw error;
			}
		}

		/**
		 * @description Calls Messaging.renderEmailTemplate; virtual so MockEmails can simulate it
		 * @return One result per body
		 */
		protected virtual List<Emails.RenderEmailTemplateBodyResult> renderEmailTemplate() {
			List<Messaging.RenderEmailTemplateBodyResult> nativeResults = Messaging.renderEmailTemplate(
				this.whoId,
				this.whatId,
				this.bodies
			);
			List<Emails.RenderEmailTemplateBodyResult> results = new List<Emails.RenderEmailTemplateBodyResult>{};
			for (Messaging.RenderEmailTemplateBodyResult nativeResult : nativeResults) {
				Emails.RenderEmailTemplateBodyResult result = new Emails.RenderEmailTemplateBodyResult(nativeResult);
				results?.add(result);
			}
			return results;
		}

		/**
		 * @description Calls the Messaging.renderStoredEmailTemplate overload the caller called
		 * Virtual so MockEmails can simulate it
		 * @return The rendered email
		 */
		protected virtual Messaging.SingleEmailMessage renderStoredEmailTemplate() {
			// Calls the caller's overload, since Messaging doesn't document the defaults of the options it leaves out
			if (this.updateEmailTemplateUsage != null) {
				return Messaging.renderStoredEmailTemplate(
					this.templateId,
					this.whoId,
					this.whatId,
					this.attachmentRetrievalOption,
					this.updateEmailTemplateUsage
				);
			} else if (this.attachmentRetrievalOption != null) {
				return Messaging.renderStoredEmailTemplate(
					this.templateId,
					this.whoId,
					this.whatId,
					this.attachmentRetrievalOption
				);
			} else {
				return Messaging.renderStoredEmailTemplate(this.templateId, this.whoId, this.whatId);
			}
		}

		/** @description Calls Messaging.reserveMassEmailCapacity; virtual so MockEmails can simulate it */
		protected virtual void reserveMassEmailCapacity() {
			Messaging.reserveMassEmailCapacity(this.amountReserved);
		}

		/** @description Calls Messaging.reserveSingleEmailCapacity; virtual so MockEmails can simulate it */
		protected virtual void reserveSingleEmailCapacity() {
			Messaging.reserveSingleEmailCapacity(this.amountReserved);
		}

		/**
		 * @description Calls Messaging.sendEmail; virtual so MockEmails can simulate it
		 * @return One result per email
		 */
		protected virtual List<Emails.SendEmailResult> sendEmail() {
			List<Messaging.Email> nativeEmails = this.unwrapEmails();
			List<Messaging.SendEmailResult> nativeResults = Messaging.sendEmail(nativeEmails, this.allOrNothing);
			return this.wrap(nativeResults);
		}

		/**
		 * @description Calls Messaging.sendEmailMessage; virtual so MockEmails can simulate it
		 * @return One result per draft
		 */
		protected virtual List<Emails.SendEmailResult> sendDraftEmail() {
			List<Messaging.SendEmailResult> nativeResults = Messaging.sendEmailMessage(
				this.draftIds,
				this.allOrNothing
			);
			return this.wrap(nativeResults);
		}

		/**
		 * @description Checks the limits the operation spends, and a draft send's draft count
		 * Virtual so MockEmails can record the costs, which the platform records for real emails
		 * @throws DatabaseLayer.LimitException When the operation would exceed a limit
		 */
		protected virtual void checkLimits() {
			Map<DatabaseLayerLimits.GovernorLimit, Integer> costs = this.getLimitCosts();
			DatabaseLayer.Limits?.check(costs);
			// Only a draft send has drafts, so this passes for every other operation
			this.checkDraftCount();
		}

		/**
		 * @description How much of each limit the operation spends
		 * @return The costs, or nothing for a reserve
		 */
		protected Map<DatabaseLayerLimits.GovernorLimit, Integer> getLimitCosts() {
			Integer numBodies = this.bodies?.size() ?? 0;
			// Unqualified, since Apex ignores case, so the emails property hides the Emails class
			return getOperationCosts(this.operation, numBodies);
		}

		/**
		 * @description Throws before Messaging.sendEmailMessage would throw its uncatchable System.LimitException
		 * @throws DatabaseLayer.LimitException When there are more than 10 drafts
		 */
		private void checkDraftCount() {
			Integer numDrafts = this.draftIds?.size() ?? 0;
			// Unqualified, since Apex ignores case, so the emails property hides the Emails class
			if (numDrafts > MAX_DRAFTS_PER_SEND) {
				DatabaseLayer.LimitException error = new DatabaseLayer.LimitException('Too many emails for request.');
				throw error;
			}
		}

		/**
		 * @description Calls the method for the request's operation
		 * @return The operation's results, or null for a reserve
		 */
		private Object runOperation() {
			Object results;
			switch on this.operation {
				when RENDER_EMAIL_TEMPLATE {
					results = this.renderEmailTemplate();
				}
				when RENDER_STORED_EMAIL_TEMPLATE {
					results = this.renderStoredEmailTemplate();
				}
				when RESERVE_MASS_EMAIL_CAPACITY {
					this.reserveMassEmailCapacity();
				}
				when RESERVE_SINGLE_EMAIL_CAPACITY {
					this.reserveSingleEmailCapacity();
				}
				when SEND_EMAIL {
					results = this.sendEmail();
				}
				when SEND_DRAFT_EMAIL {
					results = this.sendDraftEmail();
				}
			}
			return results;
		}

		/**
		 * @description Unwraps each email to send
		 * @return The emails, in the same order; null if the list is, so Messaging throws its null list exception
		 */
		private List<Messaging.Email> unwrapEmails() {
			List<Messaging.Email> nativeEmails = new List<Messaging.Email>{};
			for (Emails.Message message : this.emails ?? new List<Emails.Message>{}) {
				Messaging.Email nativeEmail = message?.toMessagingType();
				nativeEmails?.add(nativeEmail);
			}
			return (this.emails != null) ? nativeEmails : null;
		}

		/**
		 * @description Wraps each native send result
		 * @param nativeResults The native Messaging results
		 * @return The wrapped results, in the same order
		 */
		private List<Emails.SendEmailResult> wrap(List<Messaging.SendEmailResult> nativeResults) {
			List<Emails.SendEmailResult> results = new List<Emails.SendEmailResult>{};
			for (Messaging.SendEmailResult nativeResult : nativeResults) {
				Emails.SendEmailResult result = new Emails.SendEmailResult(nativeResult);
				results?.add(result);
			}
			return results;
		}
	}

	/** @description Wraps Messaging.SendEmailResult, one email's result, whose errors tests can't set */
	global virtual class SendEmailResult {
		/** @description The wrapped Messaging result, or null for a mock */
		private transient Messaging.SendEmailResult nativeResult;
		/** @description Why the email failed; empty when it sent */
		global List<Messaging.SendEmailError> errors { get; protected set; }
		/** @description Whether the email sent */
		global Boolean success {
			get {
				return this.nativeResult?.isSuccess() ?? this.errors?.isEmpty() != false;
			}
		}

		/**
		 * @description Wraps a native result; mocks pass null and set the errors themselves
		 * Copies the native errors, since the native result is transient, ex: lost from a Visualforce view state
		 * @param nativeResult The native Messaging result
		 */
		protected SendEmailResult(Messaging.SendEmailResult nativeResult) {
			this.nativeResult = nativeResult;
			this.errors = nativeResult?.getErrors();
		}

		/**
		 * @description Mirrors Messaging.SendEmailResult.getErrors()
		 * @return Why the email failed; empty when it sent
		 */
		global List<Messaging.SendEmailError> getErrors() {
			return this.errors;
		}

		/**
		 * @description Mirrors Messaging.SendEmailResult.isSuccess()
		 * @return Whether the email sent
		 */
		global Boolean isSuccess() {
			return this.success;
		}

		/**
		 * @description Unwraps the native result, for code that needs the Messaging type; null for a mock
		 * @return The wrapped Messaging.SendEmailResult
		 */
		global Messaging.SendEmailResult toMessagingType() {
			return this.nativeResult;
		}
	}
}
