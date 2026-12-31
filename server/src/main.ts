import { loadConfig } from './config.js';
import { createGatewayServer } from './index.js';
import { SupabasePersistence } from './persistence.js';
import { InvestigationWorker } from './investigation_worker.js';
import { RuntimeModelConfiguration } from './model_config.js';
import { validateOpenRouterModel } from './provider.js';

const config = loadConfig();
const persistence = new SupabasePersistence(config);
const modelConfiguration = new RuntimeModelConfiguration(
  config.openRouterModels,
  persistence,
  (model) => validateOpenRouterModel(config.openRouterApiKey, model),
);
modelConfiguration.start();
const server = createGatewayServer(config, { persistence, modelConfiguration });
server.listen(config.port, () => console.log(`Eden AI gateway listening on :${config.port}`));
const investigationWorker = new InvestigationWorker({
  persistence,
  tavilyApiKey: config.tavilyApiKey,
  tavilyBaseUrl: config.tavilyBaseUrl ?? 'https://api.tavily.com',
});
investigationWorker.start();

const shutdown = (signal: string) => {
	console.log(JSON.stringify({ signal, status: 'shutting_down' }));
	investigationWorker.stop();
	modelConfiguration.stop();
	server.close((error) => {
		if (error) {
			console.error(JSON.stringify({ signal, status: 'shutdown_failed' }));
			process.exitCode = 1;
		}
	});
};

process.once('SIGINT', () => shutdown('SIGINT'));
process.once('SIGTERM', () => shutdown('SIGTERM'));