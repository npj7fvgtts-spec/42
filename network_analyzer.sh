#!/bin/bash
#
# Network Analyzer & Optimization Tool
# Run this script to analyze your internet connection and get optimization tips
#

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Results storage
declare -A RESULTS
ISSUES=()
RECOMMENDATIONS=()

print_header() {
    echo -e "\n${BLUE}═══════════════════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${CYAN}  $1${NC}"
    echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}\n"
}

print_section() {
    echo -e "\n${YELLOW}▶ $1${NC}"
    echo -e "${YELLOW}─────────────────────────────────────────${NC}"
}

print_good() {
    echo -e "${GREEN}✓${NC} $1"
}

print_warn() {
    echo -e "${YELLOW}⚠${NC} $1"
}

print_bad() {
    echo -e "${RED}✗${NC} $1"
}

print_info() {
    echo -e "${CYAN}ℹ${NC} $1"
}

# Check if command exists
cmd_exists() {
    command -v "$1" &> /dev/null
}

print_header "NETWORK CONNECTION ANALYZER"
echo "Analyzing your internet connection..."
echo "This may take a few moments."

# ============================================================
# 1. BASIC CONNECTIVITY TEST
# ============================================================
print_section "Basic Connectivity"

if cmd_exists ping; then
    # Test Google DNS
    if ping -c 3 8.8.8.8 &> /dev/null; then
        LATENCY=$(ping -c 5 8.8.8.8 2>/dev/null | tail -1 | awk -F'/' '{print $5}')
        RESULTS["ping_google"]="$LATENCY"
        if (( $(echo "$LATENCY < 20" | bc -l) )); then
            print_good "Google DNS (8.8.8.8): ${LATENCY}ms - Excellent"
        elif (( $(echo "$LATENCY < 50" | bc -l) )); then
            print_good "Google DNS (8.8.8.8): ${LATENCY}ms - Good"
        elif (( $(echo "$LATENCY < 100" | bc -l) )); then
            print_warn "Google DNS (8.8.8.8): ${LATENCY}ms - Fair"
            ISSUES+=("Moderate latency detected (${LATENCY}ms)")
        else
            print_bad "Google DNS (8.8.8.8): ${LATENCY}ms - High latency"
            ISSUES+=("High latency detected (${LATENCY}ms)")
            RECOMMENDATIONS+=("Consider using a closer DNS server or check for network congestion")
        fi
    else
        print_bad "Cannot reach Google DNS (8.8.8.8)"
        ISSUES+=("Cannot reach external servers")
    fi

    # Test Cloudflare DNS
    if ping -c 3 1.1.1.1 &> /dev/null; then
        LATENCY_CF=$(ping -c 5 1.1.1.1 2>/dev/null | tail -1 | awk -F'/' '{print $5}')
        RESULTS["ping_cloudflare"]="$LATENCY_CF"
        print_info "Cloudflare DNS (1.1.1.1): ${LATENCY_CF}ms"
    fi

    # Packet loss test
    PACKET_LOSS=$(ping -c 20 8.8.8.8 2>/dev/null | grep -oP '\d+(?=% packet loss)' || echo "0")
    if [ "$PACKET_LOSS" -gt 0 ]; then
        print_bad "Packet loss detected: ${PACKET_LOSS}%"
        ISSUES+=("Packet loss: ${PACKET_LOSS}%")
        RECOMMENDATIONS+=("Packet loss indicates connection instability - check cable connections or Wi-Fi signal")
    else
        print_good "No packet loss detected"
    fi
else
    print_warn "ping command not available"
fi

# ============================================================
# 2. DNS PERFORMANCE
# ============================================================
print_section "DNS Performance"

if cmd_exists dig; then
    DNS_TIME=$(dig google.com +stats 2>/dev/null | grep "Query time" | awk '{print $4}')
    if [ -n "$DNS_TIME" ]; then
        RESULTS["dns_time"]="$DNS_TIME"
        if [ "$DNS_TIME" -lt 50 ]; then
            print_good "DNS resolution: ${DNS_TIME}ms - Excellent"
        elif [ "$DNS_TIME" -lt 100 ]; then
            print_good "DNS resolution: ${DNS_TIME}ms - Good"
        elif [ "$DNS_TIME" -lt 200 ]; then
            print_warn "DNS resolution: ${DNS_TIME}ms - Slow"
            ISSUES+=("Slow DNS resolution (${DNS_TIME}ms)")
            RECOMMENDATIONS+=("Consider switching to a faster DNS: 1.1.1.1 (Cloudflare) or 8.8.8.8 (Google)")
        else
            print_bad "DNS resolution: ${DNS_TIME}ms - Very slow"
            ISSUES+=("Very slow DNS resolution (${DNS_TIME}ms)")
            RECOMMENDATIONS+=("Switch to a faster DNS server immediately for better browsing experience")
        fi
    fi
elif cmd_exists nslookup; then
    DNS_START=$(date +%s%N)
    nslookup google.com &> /dev/null
    DNS_END=$(date +%s%N)
    DNS_TIME=$(( (DNS_END - DNS_START) / 1000000 ))
    print_info "DNS resolution: ${DNS_TIME}ms (approximate)"
else
    print_warn "No DNS testing tools available (dig/nslookup)"
fi

# Check current DNS servers
print_info "Current DNS servers:"
if [ -f /etc/resolv.conf ]; then
    grep "^nameserver" /etc/resolv.conf | while read -r line; do
        echo "    $line"
    done
fi

# ============================================================
# 3. DOWNLOAD SPEED TEST
# ============================================================
print_section "Speed Test"

if cmd_exists curl; then
    echo "Testing download speed..."

    # Test with a small file first
    SPEED_RESULT=$(curl -o /dev/null -w "%{speed_download}" -s --connect-timeout 10 \
        "https://speed.cloudflare.com/__down?bytes=10000000" 2>/dev/null || echo "0")

    if [ "$SPEED_RESULT" != "0" ] && [ -n "$SPEED_RESULT" ]; then
        SPEED_MBPS=$(echo "scale=2; $SPEED_RESULT * 8 / 1000000" | bc)
        RESULTS["download_speed"]="$SPEED_MBPS"

        if (( $(echo "$SPEED_MBPS > 100" | bc -l) )); then
            print_good "Download speed: ${SPEED_MBPS} Mbps - Excellent"
        elif (( $(echo "$SPEED_MBPS > 50" | bc -l) )); then
            print_good "Download speed: ${SPEED_MBPS} Mbps - Good"
        elif (( $(echo "$SPEED_MBPS > 25" | bc -l) )); then
            print_warn "Download speed: ${SPEED_MBPS} Mbps - Fair"
            ISSUES+=("Moderate download speed (${SPEED_MBPS} Mbps)")
        elif (( $(echo "$SPEED_MBPS > 10" | bc -l) )); then
            print_warn "Download speed: ${SPEED_MBPS} Mbps - Slow"
            ISSUES+=("Slow download speed (${SPEED_MBPS} Mbps)")
            RECOMMENDATIONS+=("Consider upgrading your internet plan or check for bandwidth-hogging applications")
        else
            print_bad "Download speed: ${SPEED_MBPS} Mbps - Very slow"
            ISSUES+=("Very slow download speed (${SPEED_MBPS} Mbps)")
            RECOMMENDATIONS+=("Significant speed issues detected - contact your ISP or check local network")
        fi
    else
        print_warn "Could not complete speed test"
    fi
else
    print_warn "curl not available for speed test"
fi

# ============================================================
# 4. CONNECTION QUALITY (JITTER)
# ============================================================
print_section "Connection Stability (Jitter)"

if cmd_exists ping; then
    # Measure jitter
    PING_OUTPUT=$(ping -c 20 8.8.8.8 2>/dev/null)
    if [ -n "$PING_OUTPUT" ]; then
        # Calculate jitter from ping variations
        TIMES=$(echo "$PING_OUTPUT" | grep "time=" | sed 's/.*time=\([0-9.]*\).*/\1/')
        if [ -n "$TIMES" ]; then
            # Calculate average and standard deviation for jitter
            AVG=$(echo "$TIMES" | awk '{sum+=$1} END {print sum/NR}')
            JITTER=$(echo "$TIMES" | awk -v avg="$AVG" '{sum+=($1-avg)^2} END {print sqrt(sum/NR)}')
            RESULTS["jitter"]="$JITTER"

            if (( $(echo "$JITTER < 5" | bc -l) )); then
                print_good "Jitter: ${JITTER}ms - Excellent (great for gaming/video calls)"
            elif (( $(echo "$JITTER < 15" | bc -l) )); then
                print_good "Jitter: ${JITTER}ms - Good"
            elif (( $(echo "$JITTER < 30" | bc -l) )); then
                print_warn "Jitter: ${JITTER}ms - Moderate"
                ISSUES+=("Moderate jitter may affect real-time applications")
            else
                print_bad "Jitter: ${JITTER}ms - High"
                ISSUES+=("High jitter (${JITTER}ms) - will affect video calls and gaming")
                RECOMMENDATIONS+=("High jitter indicates unstable connection - consider wired connection instead of Wi-Fi")
            fi
        fi
    fi
fi

# ============================================================
# 5. NETWORK INTERFACE INFO
# ============================================================
print_section "Network Interface"

if cmd_exists ip; then
    # Get default interface
    DEFAULT_IF=$(ip route | grep default | awk '{print $5}' | head -1)
    if [ -n "$DEFAULT_IF" ]; then
        print_info "Default interface: $DEFAULT_IF"

        # Check if wireless
        if [ -d "/sys/class/net/$DEFAULT_IF/wireless" ] || [[ "$DEFAULT_IF" == wl* ]]; then
            print_info "Connection type: Wi-Fi"

            # Get signal strength if available
            if cmd_exists iwconfig; then
                SIGNAL=$(iwconfig "$DEFAULT_IF" 2>/dev/null | grep "Signal level" | awk -F'=' '{print $3}' | awk '{print $1}')
                if [ -n "$SIGNAL" ]; then
                    print_info "Signal strength: $SIGNAL dBm"
                    # Signal strength recommendations
                    if [ "$SIGNAL" -gt -50 ]; then
                        print_good "Wi-Fi signal: Excellent"
                    elif [ "$SIGNAL" -gt -60 ]; then
                        print_good "Wi-Fi signal: Good"
                    elif [ "$SIGNAL" -gt -70 ]; then
                        print_warn "Wi-Fi signal: Fair"
                        RECOMMENDATIONS+=("Move closer to your router or consider a Wi-Fi extender")
                    else
                        print_bad "Wi-Fi signal: Weak"
                        ISSUES+=("Weak Wi-Fi signal")
                        RECOMMENDATIONS+=("Weak Wi-Fi signal - move closer to router, use ethernet, or add a mesh system")
                    fi
                fi
            fi

            RECOMMENDATIONS+=("For best performance, consider using a wired Ethernet connection")
        else
            print_info "Connection type: Wired (Ethernet)"
            print_good "Using wired connection - optimal for speed and stability"
        fi

        # Get IP address
        IP_ADDR=$(ip addr show "$DEFAULT_IF" | grep "inet " | awk '{print $2}' | cut -d'/' -f1)
        print_info "IP Address: $IP_ADDR"
    fi
elif cmd_exists ifconfig; then
    ifconfig | grep -A1 "^[a-z]" | head -6
fi

# ============================================================
# 6. ACTIVE CONNECTIONS CHECK
# ============================================================
print_section "Network Activity"

if cmd_exists ss; then
    CONN_COUNT=$(ss -t state established 2>/dev/null | wc -l)
    print_info "Active TCP connections: $((CONN_COUNT - 1))"

    if [ "$CONN_COUNT" -gt 100 ]; then
        print_warn "High number of connections - may indicate many background apps"
        RECOMMENDATIONS+=("Close unnecessary applications to free up bandwidth")
    fi
elif cmd_exists netstat; then
    CONN_COUNT=$(netstat -an 2>/dev/null | grep ESTABLISHED | wc -l)
    print_info "Active connections: $CONN_COUNT"
fi

# ============================================================
# 7. MTU CHECK
# ============================================================
print_section "MTU Configuration"

if cmd_exists ip; then
    DEFAULT_IF=$(ip route | grep default | awk '{print $5}' | head -1)
    if [ -n "$DEFAULT_IF" ]; then
        MTU=$(ip link show "$DEFAULT_IF" | grep mtu | awk '{print $5}')
        print_info "Current MTU: $MTU"

        if [ "$MTU" -eq 1500 ]; then
            print_good "MTU is set to standard value (1500)"
        elif [ "$MTU" -lt 1500 ]; then
            print_warn "MTU is lower than standard ($MTU < 1500)"
            print_info "This may be intentional for VPN or PPPoE connections"
        fi
    fi
fi

# ============================================================
# SUMMARY & RECOMMENDATIONS
# ============================================================
print_header "ANALYSIS SUMMARY"

# Print issues found
if [ ${#ISSUES[@]} -eq 0 ]; then
    print_good "No significant issues detected!"
else
    echo -e "${RED}${BOLD}Issues Found:${NC}"
    for issue in "${ISSUES[@]}"; do
        echo -e "  ${RED}•${NC} $issue"
    done
fi

echo ""

# Print recommendations
if [ ${#RECOMMENDATIONS[@]} -gt 0 ]; then
    echo -e "${YELLOW}${BOLD}Recommendations:${NC}"
    for rec in "${RECOMMENDATIONS[@]}"; do
        echo -e "  ${YELLOW}→${NC} $rec"
    done
    echo ""
fi

# General optimization tips
print_header "OPTIMIZATION TIPS"

cat << 'EOF'
📡 DNS OPTIMIZATION
   • Use fast DNS servers: 1.1.1.1 (Cloudflare) or 8.8.8.8 (Google)
   • Enable DNS over HTTPS (DoH) for security and sometimes speed
   • Consider local DNS caching (dnsmasq, unbound)

🔌 CONNECTION OPTIMIZATION
   • Use wired Ethernet instead of Wi-Fi when possible
   • For Wi-Fi: Use 5GHz band for speed, 2.4GHz for range
   • Position router centrally, away from walls and interference
   • Update router firmware regularly

💻 SYSTEM OPTIMIZATION
   • Close bandwidth-heavy applications (streaming, cloud sync)
   • Check for malware using bandwidth in background
   • Disable auto-updates during important work
   • Use QoS (Quality of Service) on router to prioritize traffic

🌐 BROWSER OPTIMIZATION
   • Use a modern browser with HTTP/2 and HTTP/3 support
   • Enable hardware acceleration
   • Clear cache and disable unnecessary extensions
   • Consider using ad blockers to reduce data transfer

🔧 ADVANCED TWEAKS
   • Adjust TCP receive window (for high-bandwidth connections)
   • Enable TCP BBR congestion control on Linux
   • Optimize MTU for your connection type
   • Consider Pi-hole for network-wide ad blocking and DNS caching

EOF

print_header "QUICK COMMANDS"

cat << 'EOF'
Change DNS (Linux):
  echo "nameserver 1.1.1.1" | sudo tee /etc/resolv.conf

Enable BBR (Linux - for high-speed connections):
  sudo sysctl -w net.core.default_qdisc=fq
  sudo sysctl -w net.ipv4.tcp_congestion_control=bbr

Check current congestion control:
  sysctl net.ipv4.tcp_congestion_control

Flush DNS cache:
  # macOS: sudo dscacheutil -flushcache
  # Linux: sudo systemd-resolve --flush-caches
  # Windows: ipconfig /flushdns

EOF

echo -e "${GREEN}Analysis complete!${NC}"
