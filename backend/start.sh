#!/bin/sh

# # on the local:
# echo "Waiting for database..."

# # Wait using timeout + MySQL ping (no extra packages needed)
# until timeout 1s bash -c "cat < /dev/null > /dev/tcp/db/3306" 2>/dev/null; do
#   echo "Waiting for database to be ready..."
#   sleep 2
# done

# echo "Database is ready!"

# npx prisma migrate deploy
# npx prisma generate

# echo "Starting application..."
# exec node index.js


# on the server:

set -e

export PRISMA_QUERY_ENGINE_LIBRARY=/app/prisma-engines/libquery_engine.so.node
export PRISMA_SCHEMA_ENGINE_BINARY=/app/prisma-engines/schema-engine
export PRISMA_QUERY_ENGINE_BINARY=/app/prisma-engines/libquery_engine.so.node

echo "Running migrations..."
npx prisma migrate deploy

echo "Starting application..."
exec node index.js
