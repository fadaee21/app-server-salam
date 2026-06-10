FROM node:20
WORKDIR /app

COPY package*.json ./
RUN npm install

# Copy everything (including prisma/ folder with schema.prisma and migrations/)
COPY . .

# Make start script executable
RUN chmod +x start.sh

EXPOSE 3001
# Use the startup script instead of directly running node
CMD ["./start.sh"]