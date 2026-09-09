import { loadConfig } from './config.js';
import { createGatewayServer } from './index.js';
import { SupabasePersistence } from './persistence.js';

const config = loadConfig();
const server = createGatewayServer(config, { persistence: new SupabasePersistence(config) });
server.listen(config.port, () => console.log(`Eden AI gateway listening on :${config.port}`));

const shutdown = (signal: string) => {
	console.log(JSON.stringify({ signal, status: 'shutting_down' }));
	server.close((error) => {
		if (error) {
			console.error(JSON.stringify({ signal, status: 'shutdown_failed' }));
			process.exitCode = 1;
		}
	});
};

process.once('SIGINT', () => shutdown('SIGINT'));
process.once('SIGTERM', () => shutdown('SIGTERM'));