#!/bin/bash
# ============================================
# ISO to Docker Conversion Script
# Disks (2): Titanic_Adventure_Out_of_Time_CD1_1996_WIN-MAC.iso, Titanic_Adventure_Out_of_Time_CD2_1996_WIN-MAC.iso
# Image: titanic_adventure_out_of_time:latest
# ============================================

set -euo pipefail

IMAGE_NAME="titanic_adventure_out_of_time"
IMAGE_TAG="latest"
WORK_DIR="./iso2docker_workdir"
ROOTFS_DIR="${WORK_DIR}/rootfs"

# All ISO disk images to process (in order)
ISO_FILES=("Titanic_Adventure_Out_of_Time_CD1_1996_WIN-MAC.iso" "Titanic_Adventure_Out_of_Time_CD2_1996_WIN-MAC.iso")

echo "🐳 ISO to Docker Converter"
echo "=========================="
echo "   Disks : ${#ISO_FILES[@]}"
echo "   Image : ${IMAGE_NAME}:${IMAGE_TAG}"
echo ""

# Check prerequisites
command -v docker >/dev/null 2>&1 || { echo "❌ Docker is required but not installed."; exit 1; }

# Detect OS and available tools
OS_TYPE="$(uname -s)"
if [ "${OS_TYPE}" = "Darwin" ]; then
    echo "🍎 macOS detected"
    if command -v 7z >/dev/null 2>&1; then
        EXTRACT_METHOD="7z"
    elif command -v 7zz >/dev/null 2>&1; then
        EXTRACT_METHOD="7zz"
    else
        echo "❌ p7zip is required on macOS. Install with: brew install p7zip"
        exit 1
    fi
else
    echo "🐧 Linux detected"
    EXTRACT_METHOD="mount"
    command -v unsquashfs >/dev/null 2>&1 || { echo "❌ squashfs-tools is required. Install with: sudo apt install squashfs-tools"; exit 1; }
fi

# Verify all ISO files exist
for ISO in "${ISO_FILES[@]}"; do
    if [ ! -f "${ISO}" ]; then
        echo "❌ ISO file not found: ${ISO}"
        echo "   Place all ISO files in the current directory."
        exit 1
    fi
done

# Create working directories
echo "📁 Creating work directory..."
mkdir -p "${ROOTFS_DIR}"

# Extract ISO using the appropriate method
extract_iso() {
    local ISO="$1"
    local EXTRACT_DIR="$2"
    mkdir -p "${EXTRACT_DIR}"

    if [ "${EXTRACT_METHOD}" = "7z" ] || [ "${EXTRACT_METHOD}" = "7zz" ]; then
        echo "   Extracting with ${EXTRACT_METHOD}..."
        ${EXTRACT_METHOD} x "${ISO}" -o"${EXTRACT_DIR}" -y > /dev/null
    else
        # Linux: mount and copy
        local MOUNT_DIR="${EXTRACT_DIR}_mnt"
        mkdir -p "${MOUNT_DIR}"
        sudo mount -t iso9660 -o loop,ro "${ISO}" "${MOUNT_DIR}"

        if [ -f "${MOUNT_DIR}/live/filesystem.squashfs" ]; then
            echo "   Found squashfs (Live ISO)"
            sudo unsquashfs -d "${EXTRACT_DIR}" "${MOUNT_DIR}/live/filesystem.squashfs"
        elif [ -f "${MOUNT_DIR}/casper/filesystem.squashfs" ]; then
            echo "   Found squashfs (Casper)"
            sudo unsquashfs -d "${EXTRACT_DIR}" "${MOUNT_DIR}/casper/filesystem.squashfs"
        elif [ -f "${MOUNT_DIR}/install/filesystem.squashfs" ]; then
            echo "   Found squashfs (Install)"
            sudo unsquashfs -d "${EXTRACT_DIR}" "${MOUNT_DIR}/install/filesystem.squashfs"
        else
            echo "   No squashfs found — copying ISO contents directly"
            cp -a "${MOUNT_DIR}"/. "${EXTRACT_DIR}"/
        fi

        sudo umount "${MOUNT_DIR}"
        rmdir "${MOUNT_DIR}"
    fi
}

# Process each disk image
DISK_NUM=0
for ISO in "${ISO_FILES[@]}"; do
    DISK_NUM=$((DISK_NUM + 1))
    EXTRACT_DIR="${WORK_DIR}/extract_${DISK_NUM}"

    echo "💿 [${DISK_NUM}/${#ISO_FILES[@]}] Processing: ${ISO}"
    extract_iso "${ISO}" "${EXTRACT_DIR}"

    echo "🔀 Merging disk ${DISK_NUM} into rootfs..."
    cp -a "${EXTRACT_DIR}"/. "${ROOTFS_DIR}"/
    rm -rf "${EXTRACT_DIR}"
    echo ""
done

# Create Dockerfile
echo "📝 Generating Dockerfile..."
cat > "${WORK_DIR}/Dockerfile" << 'DOCKERFILE'
FROM scratch
ADD rootfs/ /
CMD ["/bin/bash"]
DOCKERFILE

# Build Docker image
echo "🔨 Building Docker image..."
cd "${WORK_DIR}"
sudo docker build -t "${IMAGE_NAME}:${IMAGE_TAG}" .

echo ""
echo "✅ Done! Image built successfully from ${#ISO_FILES[@]} disk image(s)."
echo ""
echo "Run your container:"
echo "   docker run -it ${IMAGE_NAME}:${IMAGE_TAG}"
echo ""

# Cleanup
read -p "🧹 Clean up work directory? [y/N] " cleanup
if [[ "${cleanup}" =~ ^[Yy]$ ]]; then
    cd ..
    sudo rm -rf "${WORK_DIR}"
    echo "   Cleaned up."
fi
