# Stage 1: Build static assets
FROM node:20-alpine as builder
WORKDIR /app
COPY package*.json ./
RUN npm config set registry https://npm.iranserver.com/repository/npm/ && npm install

# Accept the variable from docker-compose build args
ARG VITE_API_URL
ENV VITE_API_URL=$VITE_API_URL

COPY . .
RUN npm run build

# Stage 2: Serve files using lightweight Nginx container
FROM nginx:alpine
COPY --from=builder /app/dist /usr/share/nginx/html
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
