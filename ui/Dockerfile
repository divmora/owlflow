# Development Dockerfile for OwlFlow UI with hot-reloading
FROM node:26-alpine

# Set working directory
WORKDIR /app

# Install pnpm (Node 25+ no longer bundles Corepack)
RUN npm install -g pnpm@12.26.0

# Copy package descriptors for optimal caching
COPY package.json pnpm-lock.yaml* pnpm-workspace.yaml ./

# Install all dependencies
RUN pnpm install

# Copy source files
COPY . .

# Expose Vite dev server port
EXPOSE 5173

# Run Vite dev server with host binding for container networking
CMD ["pnpm", "dev", "--host", "0.0.0.0", "--port", "5173"]
