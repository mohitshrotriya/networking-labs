#!/bin/bash

echo "🚀 Auto-deploy script shuru hua..."
echo "Har 10 second mein GitHub check karega"

while true; do
    # GitHub se latest check karo
    git fetch origin main 2>/dev/null
    
    LOCAL=$(git rev-parse HEAD)
    REMOTE=$(git rev-parse origin/main)
    
    if [ "$LOCAL" != "$REMOTE" ]; then
        echo "✅ Naya commit mila! Deploy ho raha hai..."
        git pull origin main
        mdbook build
        cp -r book/* /home/mohit-shrotriya/networking-labs-src/book/
        echo "🎉 Deploy complete! $(date)"
    else
        echo "⏳ Koi change nahi... $(date)"
    fi
    
    sleep 10
done
