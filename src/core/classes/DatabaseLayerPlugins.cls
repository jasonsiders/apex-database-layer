/** @description Loads the DML, email, and SOQL plugins that DatabaseLayerParameter__mdt records register */
public class DatabaseLayerPlugins {
	// **** CONSTANTS **** //
	/** @description The DatabaseLayerParameter__mdt that names the DML plugin's class */
	private static final String DML_PLUGIN_PARAMETER = 'DmlPreAndPostProcessor';
	/** @description The DatabaseLayerParameter__mdt that names the email plugin's class */
	private static final String EMAIL_PLUGIN_PARAMETER = 'EmailPreAndPostProcessor';
	/** @description The DatabaseLayerParameter__mdt that names the SOQL plugin's class */
	private static final String SOQL_PLUGIN_PARAMETER = 'SoqlPreAndPostProcessor';

	// **** PUBLIC **** //
	/**
	 * @description The DML pre and post processor registered by the DmlPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Dml.PreAndPostProcessor Dml { get; private set; }
	/**
	 * @description The email pre and post processor registered by the EmailPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Emails.PreAndPostProcessor Emails { get; private set; }
	/**
	 * @description The SOQL pre and post processor registered by the SoqlPreAndPostProcessor parameter, or null
	 * Tests set it directly to register a plugin without a parameter
	 */
	@TestVisible
	public Soql.PreAndPostProcessor Soql { get; private set; }

	/**
	 * @description Takes the factory, which only DatabaseLayer has, so callers go through DatabaseLayer.Plugins
	 * @param factory The DatabaseLayer factory instance
	 */
	public DatabaseLayerPlugins(DatabaseLayer factory) {
	}

	/** @description Loads the plugins the parameters name; tests call it again after mocking a parameter */
	public void init() {
		DatabaseLayer.Utils?.resetParameters();
		DatabaseLayerPlugins.Loader loader = new DatabaseLayerPlugins.Loader(this);
		this.Dml = (Dml.PreAndPostProcessor) loader?.load(DML_PLUGIN_PARAMETER, Dml.PreAndPostProcessor.class);
		this.Emails = (Emails.PreAndPostProcessor) loader
			?.load(EMAIL_PLUGIN_PARAMETER, Emails.PreAndPostProcessor.class);
		this.Soql = (Soql.PreAndPostProcessor) loader?.load(SOQL_PLUGIN_PARAMETER, Soql.PreAndPostProcessor.class);
	}

	/**
	 * @description Initializes a plugin instance based on a named DatabaseLayerParameter__mdt record
	 * A plugin that fails to load is skipped with a warning, so a bad parameter can't break every operation
	 * @param parameterName The DeveloperName of the parameter containing the plugin class name
	 * @return The instantiated plugin object, or null if initialization fails
	 */
	public Object initPlugin(String parameterName) {
		String className;
		try {
			className = DatabaseLayer.Utils?.getParameter(parameterName);
			return (className != null) ? Type.forName(className)?.newInstance() : null;
		} catch (Exception error) {
			this.logInvalidPlugin(parameterName, className, error);
			return null;
		}
	}

	// **** PRIVATE **** //
	/**
	 * @description Warns in the debug log that a parameter's plugin failed to load and was skipped
	 * @param parameterName The DeveloperName of the parameter that names the plugin
	 * @param className The class name the parameter holds
	 * @param error Why the plugin failed to load
	 */
	private void logInvalidPlugin(String parameterName, String className, Exception error) {
		String source = DatabaseLayerPlugins.class.getName();
		String message = source + ': Invalid "' + parameterName + '": "' + className + '". Details: ' + error;
		System.debug(System.LoggingLevel.WARN, message);
	}

	/** @description Loads the plugin each parameter names; one instance serves every parameter that names its class */
	private class Loader {
		/** @description The plugins being loaded, which build each new instance */
		private final DatabaseLayerPlugins plugins;
		/** @description The plugins loaded so far, keyed by lowercase class name */
		private final Map<String, Object> pluginsByClassName;

		/**
		 * @description Starts a load with no plugins loaded
		 * @param plugins The plugins being loaded, which build each new instance
		 */
		private Loader(DatabaseLayerPlugins plugins) {
			this.plugins = plugins;
			this.pluginsByClassName = new Map<String, Object>{};
		}

		/**
		 * @description Loads the plugin a parameter names, if it implements the plugin interface
		 * Skips a plugin of the wrong type, since a TypeException would break every DatabaseLayer call
		 * @param parameterName The DeveloperName of the parameter containing the plugin class name
		 * @param pluginInterface The interface the plugin must implement, ex: Dml.PreAndPostProcessor
		 * @return The plugin, or null if it fails to load or doesn't implement the interface
		 */
		private Object load(String parameterName, Type pluginInterface) {
			String className = DatabaseLayer.Utils?.getParameter(parameterName);
			Object plugin = this.findOrInit(parameterName, className);
			Boolean isImplemented = this.isImplemented(plugin, className, pluginInterface);
			return isImplemented ? plugin : null;
		}

		/**
		 * @description Reuses the instance of an earlier parameter with the same class, so each class loads, and warns, once
		 * @param parameterName The DeveloperName of the parameter containing the plugin class name
		 * @param className The class name the parameter holds
		 * @return The plugin, or null if it fails to load
		 */
		private Object findOrInit(String parameterName, String className) {
			// Lowercase, since Apex class names ignore case but map keys don't
			String key = className?.toLowerCase();
			Boolean isLoaded = this.pluginsByClassName?.containsKey(key);
			Object plugin = isLoaded ? this.pluginsByClassName?.get(key) : this.plugins?.initPlugin(parameterName);
			this.pluginsByClassName?.put(key, plugin);
			return plugin;
		}

		/**
		 * @description Checks a loaded plugin's class against the plugin interface
		 * @param plugin The plugin, or null if it failed to load
		 * @param className The class name the plugin was built from
		 * @param pluginInterface The interface the plugin must implement
		 * @return True if the plugin loaded and implements the interface
		 */
		private Boolean isImplemented(Object plugin, String className, Type pluginInterface) {
			// A loaded plugin's class name resolves, since initPlugin built the plugin from it
			Type pluginType = (plugin != null) ? Type.forName(className) : null;
			return pluginType != null && pluginInterface?.isAssignableFrom(pluginType) == true;
		}
	}
}
