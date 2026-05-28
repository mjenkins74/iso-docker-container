#!/bin/bash
# Export Docker image as a portable .tar file
# Run this after building the image with convert.sh

IMAGE="Titanic_Adventure_Out_of_Time:latest"
OUTPUT="Titanic_Adventure_Out_of_Time_latest.tar"

echo "📦 Saving ${IMAGE} to ${OUTPUT}..."
docker save -o "${OUTPUT}" "${IMAGE}"
echo "✅ Done! Transfer ${OUTPUT} to another machine and load it with:"
echo "   docker load -i ${OUTPUT}"
