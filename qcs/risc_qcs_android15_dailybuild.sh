
#!/bin/bash
set -eo pipefail

###############################################################################
# Qualcomm QCS6490 Android 15 Daily Build
# Supported Projects: DS011, AOM2721
#
# Workflow:
# 1. Verify Android source
# 2. Check existing UFS/eMMC outputs
# 3. Skip build if both outputs exist
# 4. Build Android if outputs are missing
# 5. Validate UFS/eMMC outputs
# 6. Generate Azure environment
#
# Package generation is handled by a separate Azure DevOps task.
###############################################################################

log() {
    echo ""
    echo "===================================================="
    echo "[ADV] $1"
    echo "===================================================="
}

error() {
    echo "[ERROR] $1" >&2
    exit 1
}

warn() {
    echo "[WARN] $1"
}

###############################################################################
# Project Configuration
###############################################################################

PROJECT="${PROJECT:?PROJECT must be DS011 or AOM2721}"

case "$PROJECT" in
    DS011)
        CURR_PATH="/workspace/DS011_Android15"
        ;;
    AOM2721)
        CURR_PATH="/workspace/AOM2721_Android15"
        ;;
    *)
        error "Unsupported PROJECT: $PROJECT"
        ;;
esac

###############################################################################
# Configuration
###############################################################################

DATE="$(date +%Y%m%d)"
STORED="stored"

VERSION_NUMBER="${VERSION_NUMBER:?VERSION_NUMBER is required}"
OS_DISTRO="${OS_DISTRO:-Android15}"
KERNEL_VERSION="${KERNEL_VERSION:-unknown}"
CHIP_NAME="${CHIP_NAME:-QCS6490}"
RAM_SIZE="${RAM_SIZE:-unknown}"

UFS_BUILD_DIR="$CURR_PATH/output/FlatBuild_ufs"
EMMC_BUILD_DIR="$CURR_PATH/output/FlatBuild_emmc"

UFS_DIR="$UFS_BUILD_DIR/ufs"
EMMC_DIR="$EMMC_BUILD_DIR/emmc"

###############################################################################
# Start
###############################################################################

log "QCS6490 Android 15 Daily Build Started"

echo "[ADV] DATE           = $DATE"
echo "[ADV] PROJECT        = $PROJECT"
echo "[ADV] PRODUCT        = ${PRODUCT:-}"
echo "[ADV] WORKSPACE      = $CURR_PATH"
echo "[ADV] OS_DISTRO      = $OS_DISTRO"
echo "[ADV] KERNEL_VERSION = $KERNEL_VERSION"
echo "[ADV] CHIP_NAME      = $CHIP_NAME"
echo "[ADV] RAM_SIZE       = $RAM_SIZE"
echo "[ADV] STORAGE        = ${STORAGE:-}"
echo "[ADV] VERSION_NUMBER = $VERSION_NUMBER"

###############################################################################
# Verify Existing Android Source
###############################################################################

log "Checking Existing Android Source"

[ -d "$CURR_PATH" ] || error "Android workspace not found: $CURR_PATH"

cd "$CURR_PATH"

for dir in work_vendor work_qssi adsp_proc; do
    [ -d "$CURR_PATH/$dir" ] || error "Required source directory missing: $dir"
    echo "[ADV] Source verified: $dir"
done

echo "[ADV] Existing Android source verified."
echo "[ADV] Repo Init : SKIPPED"
echo "[ADV] Repo Sync : SKIPPED"
echo "[ADV] Git LFS   : SKIPPED"

###############################################################################
# Check Existing Build Outputs
###############################################################################

log "Checking Existing Android Build Outputs"

UFS_AVAILABLE=0
EMMC_AVAILABLE=0

if [ -d "$UFS_DIR" ] && [ -n "$(ls -A "$UFS_DIR" 2>/dev/null)" ]; then
    UFS_AVAILABLE=1
    echo "[ADV] Existing UFS output found: $UFS_DIR"
else
    warn "UFS output missing or empty."
fi

if [ -d "$EMMC_DIR" ] && [ -n "$(ls -A "$EMMC_DIR" 2>/dev/null)" ]; then
    EMMC_AVAILABLE=1
    echo "[ADV] Existing eMMC output found: $EMMC_DIR"
else
    warn "eMMC output missing or empty."
fi

###############################################################################
# Decide Whether Android Build Is Required
###############################################################################

BUILD_REQUIRED=0

if [ "$UFS_AVAILABLE" -eq 1 ] && [ "$EMMC_AVAILABLE" -eq 1 ]; then
    echo "[ADV] Both UFS and eMMC outputs already exist."
    echo "[ADV] Skipping Android full build."
    echo "[ADV] Reusing existing build outputs."
else
    BUILD_REQUIRED=1
    echo "[ADV] One or more outputs are missing."
    echo "[ADV] Android full build is required."
fi

###############################################################################
# Execute Android Build If Required
###############################################################################

BUILD_DURATION=0

if [ "$BUILD_REQUIRED" -eq 1 ]; then

    log "$PROJECT Android 15 Full Build Started"

    [ -f "$CURR_PATH/advantech_script_files/advantech_envsetup.sh" ] || \
        error "Environment setup script missing."

    [ -f "$CURR_PATH/advantech_script_files/advantech_toolchain_setup.sh" ] || \
        error "Toolchain setup script missing."

    [ -f "$CURR_PATH/advantech_script_files/advantech_build_all.sh" ] || \
        error "Android build script missing."

    cd "$CURR_PATH"

    source advantech_script_files/advantech_envsetup.sh
    source advantech_script_files/advantech_toolchain_setup.sh

    echo "[ADV] Customer     = ${QCOM_6490_BUILD_CUSTOMER:-}"
    echo "[ADV] Build Number = ${QCOM_6490_BUILD_NUMBER:-}"
    echo "[ADV] JOBS_NUM     = ${JOBS_NUM:-}"
    echo "[ADV] CPU_NUM      = ${CPU_NUM:-}"

    BUILD_START_TIME="$(date +%s)"

    echo "[ADV] Starting Android 15 build..."
    bash advantech_script_files/advantech_build_all.sh

    BUILD_END_TIME="$(date +%s)"
    BUILD_DURATION=$((BUILD_END_TIME - BUILD_START_TIME))

    echo "[ADV] Android build completed."
    echo "[ADV] Build duration: $BUILD_DURATION seconds"
fi

###############################################################################
# Validate UFS and eMMC Outputs
###############################################################################

log "Validating Build Outputs"

[ -d "$UFS_DIR" ] || error "UFS output missing: $UFS_DIR"
[ -n "$(ls -A "$UFS_DIR" 2>/dev/null)" ] || error "UFS output is empty."

[ -d "$EMMC_DIR" ] || error "eMMC output missing: $EMMC_DIR"
[ -n "$(ls -A "$EMMC_DIR" 2>/dev/null)" ] || error "eMMC output is empty."

echo "[ADV] UFS output verified."
echo "[ADV] eMMC output verified."

du -sh "$UFS_DIR"
du -sh "$EMMC_DIR"

###############################################################################
# Internal Packaging Disabled
###############################################################################

log "Skipping Internal Package Generation"

echo "[ADV] UFS build output : $UFS_DIR"
echo "[ADV] eMMC build output: $EMMC_DIR"
echo "[ADV] Internal TGZ packaging: DISABLED"
echo "[ADV] Internal MD5 generation: DISABLED"
echo "[ADV] External Azure DevOps task will generate packages."

###############################################################################
# Generate Azure Environment
###############################################################################

log "Generating Azure Environment"

cat > "$CURR_PATH/azure_env.sh" <<EOF
#!/bin/bash

export PROJECT="$PROJECT"
export DATE="$DATE"
export STORED="$STORED"
export UFS_DIR="$UFS_DIR"
export EMMC_DIR="$EMMC_DIR"
export UFS_AVAILABLE="1"
export EMMC_AVAILABLE="1"
EOF

echo "[ADV] Azure environment generated."

###############################################################################
# Final Verification
###############################################################################

log "Daily Build Output"

echo "[ADV] PROJECT        : $PROJECT"
echo "[ADV] UFS_DIR        : $UFS_DIR"
echo "[ADV] EMMC_DIR       : $EMMC_DIR"
echo "[ADV] BUILD_REQUIRED : $BUILD_REQUIRED"
echo "[ADV] BUILD_DURATION : $BUILD_DURATION seconds"

echo ""
echo "[ADV] UFS output:"
du -sh "$UFS_DIR"

echo ""
echo "[ADV] eMMC output:"
du -sh "$EMMC_DIR"

echo ""
echo "[ADV] Internal packaging: DISABLED"
echo "[ADV] External pipeline packaging: ENABLED"

###############################################################################
# Complete
###############################################################################

log "$PROJECT QCS6490 Android 15 Daily Build Completed Successfully"

exit 0
