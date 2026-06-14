#!/bin/sh
set -e

export PRISMA_QUERY_ENGINE_LIBRARY=/app/prisma-engines/libquery_engine.so.node
export PRISMA_SCHEMA_ENGINE_BINARY=/app/prisma-engines/schema-engine
export PRISMA_QUERY_ENGINE_BINARY=/app/prisma-engines/libquery_engine.so.node

echo "Running migrations..."
npx prisma migrate deploy

echo "Starting application..."
exec node index.js
