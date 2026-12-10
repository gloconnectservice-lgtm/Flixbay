# API Flixbay (Node 18+). Variables : MONGODB_URI, JWT_SECRET, TMDB_*, ADMIN_EMAIL, ADMIN_PASSWORD
FROM node:20-alpine
WORKDIR /app
COPY package*.json ./
RUN npm install --omit=dev
COPY src ./src
ENV NODE_ENV=production
EXPOSE 3000
CMD ["node", "src/server.js"]
