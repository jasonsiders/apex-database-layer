/** @description Stands in for Database.Error, which can't be constructed, so tests can build DML failures */
@IsTest
public class MockError {
	// **** CONSTANTS **** //
	/** @description An exception's real status code is only available inside a real DML operation */
	private static final String MOCK_STATUS_CODE = 'MOCK_DML';

	// **** MEMBERS **** //
	/** @description Named to match Database.Error's JSON, which toDatabaseError deserializes into */
	private String message;
	/** @description Named to match Database.Error's JSON, which toDatabaseError deserializes into */
	private String statusCode;

	// **** PUBLIC **** //
	/**
	 * @description Copies the exception's message, with a placeholder status code
	 * @param error The exception to convert to a mock error
	 */
	public MockError(Exception error) {
		this.message = error?.getMessage();
		this.statusCode = MOCK_STATUS_CODE;
	}

	/** @description Builds a mock error from a blank System.DmlException */
	public MockError() {
		this(new System.DmlException());
	}

	/**
	 * @description Converts the mock error to a Database.Error instance
	 * @return Database.Error representation of this mock error
	 */
	public Database.Error toDatabaseError() {
		String serialized = JSON.serialize(this);
		return (Database.Error) JSON.deserialize(serialized, Database.Error.class);
	}

	/**
	 * @description Converts the mock error to a DmlException, with the message format of a real one
	 * @return DmlException representation of this mock error
	 */
	public System.DmlException toDmlException() {
		System.DmlException error = new System.DmlException();
		String dmlMessage =
			'DML failed. First exception on row X; first error: ' +
			this.statusCode +
			', ' +
			this.message +
			': []';
		error?.setMessage(dmlMessage);
		return error;
	}
}
