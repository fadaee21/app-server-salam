FROM node:20
WORKDIR /app

COPY package*.json ./
RUN npm config set registry https://npm.iranserver.com/repository/npm/ && npm install

COPY . .

# Place pre-downloaded Prisma engine binaries
# RUN mkdir -p /app/prisma-engines && \
#     mv /app/libquery_engine.so.node /app/prisma-engines/ && \
#     mv /app/schema-engine /app/prisma-engines/ && \
#     chmod +x /app/prisma-engines/*

# ENV PRISMA_QUERY_ENGINE_LIBRARY=/app/prisma-engines/libquery_engine.so.node
# ENV PRISMA_SCHEMA_ENGINE_BINARY=/app/prisma-engines/schema-engine
# ENV PRISMA_QUERY_ENGINE_BINARY=/app/prisma-engines/libquery_engine.so.node

# Generate Prisma client at build time, using local engines (no network needed)
RUN npx prisma generate

RUN chmod +x start.sh

EXPOSE 3001
CMD ["./start.sh"]
