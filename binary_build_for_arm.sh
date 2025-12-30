#!/bin/bash

REPO_URL="https://github.com/assetto-corsa-web/accweb.git"
TEMP_DIR="accweb_build_temp"
IMAGE_NAME="accweb_temp_builder"
DIST_DIR="accweb_dist"

rm -rf $TEMP_DIR $DIST_DIR

git clone $REPO_URL $TEMP_DIR
cd $TEMP_DIR

# --- THREE-STAGE DOCKERFILE ---
cat <<EOF > Dockerfile.build
# STAGE 1: Build the Frontend
FROM node:20-bookworm AS frontend-builder
WORKDIR /app/public
COPY public/package*.json ./
RUN npm install
COPY public/ .
RUN npm run build

# STAGE 2: Build the Go Binary
FROM golang:1.23-bookworm AS go-builder
WORKDIR /app
COPY . .
# Copy the built frontend from the previous stage
COPY --from=frontend-builder /app/public/dist ./public/dist
RUN CGO_ENABLED=0 go build -o accweb ./cmd

# STAGE 3: Final Package
FROM alpine:latest
WORKDIR /dist
COPY --from=go-builder /app/accweb .
COPY --from=go-builder /app/dev_config.yml ./config.yml
# Even though it's embedded, some apps still look for the public folder
COPY --from=frontend-builder /app/public/dist ./public/dist
EOF

echo "--- Building inside Docker (Frontend + Backend) ---"
docker build -t $IMAGE_NAME -f Dockerfile.build .

if [ $? -eq 0 ]; then
    echo "--- Extracting binary ---"
    id=$(docker create $IMAGE_NAME)
    mkdir -p ../$DIST_DIR
    docker cp $id:/dist/. ../$DIST_DIR/
    docker rm -v $id
    
    cd ..
    rm -rf $TEMP_DIR
    docker rmi $IMAGE_NAME
    echo "------------------------------------------------"
    echo "SUCCESS! Run the app with:"
    echo "cd $DIST_DIR && ./accweb"
else
    echo "--- BUILD FAILED ---"
    cd ..
    exit 1
fi