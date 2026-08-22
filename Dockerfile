FROM node:20-alpine AS base

WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm install --omit=dev

COPY . .

USER node
EXPOSE 8081
ENV NODE_ENV=production
CMD ["npm", "start"] 
