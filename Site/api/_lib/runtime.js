// What the deployed functions run on: the database named by DATABASE_URL and
// one service per environment, made on first use.

import { openDatabase } from './database.js';
import { createService } from './service.js';

let db = null;
const services = {};

export function serve(environment, action) {
  return (request) => {
    db ??= openDatabase(process.env.DATABASE_URL);
    services[environment] ??= createService({ environment, db });
    return services[environment].handle(action, request);
  };
}
