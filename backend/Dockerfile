FROM registry.liara.ir/library/node:20
WORKDIR /app

COPY package*.json ./
RUN npm install

COPY . .

RUN chmod +x start.sh

EXPOSE 3001
CMD ["./start.sh"]