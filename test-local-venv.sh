#!/bin/bash

# Local test script with virtual environment support
# Creates a single .venv at repository root (best practice)

# Get the script directory and ensure we're in the project root
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$SCRIPT_DIR"

echo "🧪 Running local tests with virtual environment..."
echo "📁 Working directory: $(pwd)"
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Track test results
FAILED_TESTS=0

# Detect Python command
if command -v python3.11 &> /dev/null; then
    PYTHON_CMD="python3.11"
elif command -v python3 &> /dev/null; then
    PYTHON_CMD="python3"
elif command -v python &> /dev/null; then
    PYTHON_CMD="python"
else
    echo -e "${RED}✗ Python not found. Please install Python 3.11+${NC}"
    exit 1
fi

echo -e "${YELLOW}Using Python: $PYTHON_CMD${NC}"
$PYTHON_CMD --version
echo ""

# Create virtual environment at repository root if it doesn't exist
VENV_DIR="$SCRIPT_DIR/.venv"
if [ ! -d "$VENV_DIR" ]; then
    echo -e "${YELLOW}Creating virtual environment at .venv...${NC}"
    $PYTHON_CMD -m venv "$VENV_DIR"
    echo -e "${GREEN}✓ Virtual environment created${NC}"
else
    echo -e "${GREEN}✓ Using existing virtual environment at .venv${NC}"
fi
echo ""

# Activate virtual environment
echo -e "${YELLOW}Activating virtual environment...${NC}"
source "$VENV_DIR/bin/activate"

# Upgrade pip
echo -e "${YELLOW}Upgrading pip...${NC}"
pip install --quiet --upgrade pip
echo ""

# Function to run a test and track results
run_test() {
    local test_name=$1
    local test_command=$2
    local original_dir=$(pwd)
    
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${YELLOW}Testing: $test_name${NC}"
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    
    # Run the test command, capture exit code
    cd "$SCRIPT_DIR"
    if eval "$test_command"; then
        echo -e "${GREEN}✓ $test_name passed${NC}"
        echo ""
        cd "$SCRIPT_DIR"
        return 0
    else
        echo -e "${RED}✗ $test_name failed${NC}"
        echo ""
        cd "$SCRIPT_DIR"
        FAILED_TESTS=$((FAILED_TESTS + 1))
        return 1
    fi
}

# Test 1: Main FastAPI
if [ -d "servers/fastapi" ]; then
    run_test "Main FastAPI" "
    cd servers/fastapi && \
    echo 'Installing FastAPI dependencies...' && \
    if [ -f \"pyproject.toml\" ]; then
        pip install --quiet -e . && \
        pip install --quiet pytest pytest-asyncio pytest-cov
    else
        pip install --quiet alembic aiohttp aiomysql aiosqlite asyncpg fastapi[standard] \
            pathvalidate pdfplumber chromadb sqlmodel \
            anthropic google-genai openai fastmcp dirtyjson && \
        pip install --quiet pytest pytest-asyncio pytest-cov
    fi && \
    export APP_DATA_DIRECTORY=/tmp/app_data && \
    export TEMP_DIRECTORY=/tmp/presenton && \
    export DATABASE_URL=sqlite+aiosqlite:///./test.db && \
    export DISABLE_ANONYMOUS_TRACKING=true && \
    export DISABLE_IMAGE_GENERATION=true && \
    export PYTHONPATH=\$(pwd) && \
    python -m pytest tests/ -v --tb=short
    "
else
    echo -e "${YELLOW}⚠ servers/fastapi not found, skipping${NC}"
    echo ""
fi

# Test 2: Electron FastAPI
if [ -d "electron/servers/fastapi" ]; then
    run_test "Electron FastAPI" "
    cd electron/servers/fastapi && \
    echo 'Installing Electron FastAPI dependencies...' && \
    if [ -f \"pyproject.toml\" ]; then
        pip install --quiet -e . && \
        pip install --quiet pytest pytest-asyncio pytest-cov
    else
        pip install --quiet alembic aiohttp aiomysql aiosqlite asyncpg fastapi[standard] \
            pathvalidate pdfplumber chromadb sqlmodel \
            anthropic google-genai openai fastmcp dirtyjson && \
        pip install --quiet pytest pytest-asyncio pytest-cov
    fi && \
    export APP_DATA_DIRECTORY=/tmp/app_data && \
    export TEMP_DIRECTORY=/tmp/presenton && \
    export DATABASE_URL=sqlite+aiosqlite:///./test.db && \
    export DISABLE_ANONYMOUS_TRACKING=true && \
    export DISABLE_IMAGE_GENERATION=true && \
    export PYTHONPATH=\$(pwd) && \
    python -m pytest tests/ -v # --tb=short
    "
else
    echo -e "${YELLOW}⚠ electron/servers/fastapi not found, skipping${NC}"
    echo ""
fi

# Deactivate venv before Node.js tests
deactivate

# Test 3: Main Next.js (SKIPPED - requires interactive ESLint setup)
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${YELLOW}Skipping: Main Next.js (lint & build)${NC}"
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${YELLOW}⚠ Next.js tests skipped (requires interactive ESLint configuration)${NC}"
echo -e "${YELLOW}  To test manually: cd servers/nextjs && npm run lint && npm run build${NC}"
echo ""

# Test 4: Electron Next.js (SKIPPED - requires interactive ESLint setup)
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${YELLOW}Skipping: Electron Next.js (lint & build)${NC}"
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${YELLOW}⚠ Next.js tests skipped (requires interactive ESLint configuration)${NC}"
echo -e "${YELLOW}  To test manually: cd electron/servers/nextjs && npm run lint && npm run build${NC}"
echo ""

# Test 5: podman Build (optional, skip if podman not available)
if command -v podman &> /dev/null && [ -f "Dockerfile" ]; then
    run_test "podman Build (OpenShift-compatible)" "
    podman build -t presenton:test -f Dockerfile . && \
    podman images | grep presenton:test && \
    echo 'Verifying non-root user...' && \
    podman run --rm presenton:test whoami | grep -q appuser && \
    echo '✓ Container runs as non-root user (appuser)'
    "
else
    if [ ! -f "Dockerfile" ]; then
        echo -e "${YELLOW}⚠ Dockerfile not found, skipping podman build test${NC}"
    else
        echo -e "${YELLOW}⚠ podman not found, skipping podman build test${NC}"
    fi
    echo ""
fi

# Summary
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "${GREEN}✅ All tests passed! Ready to push.${NC}"
    echo ""
    echo -e "${YELLOW}Virtual environment location: .venv${NC}"
    echo -e "${YELLOW}To clean up: rm -rf .venv${NC}"
    echo -e "${YELLOW}To reuse venv: source .venv/bin/activate${NC}"
    exit 0
else
    echo -e "${RED}❌ $FAILED_TESTS test(s) failed. Please fix before pushing.${NC}"
    exit 1
fi
