# AUTHENTIC API. Build from the server/ folder: docker build -t authentic-api server
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
ENV DOTNET_CLI_TELEMETRY_OPTOUT=1
WORKDIR /src
COPY src/Authentic.Api/Authentic.Api.csproj src/Authentic.Api/
RUN dotnet restore src/Authentic.Api
COPY src/ src/
RUN dotnet publish src/Authentic.Api -c Release --no-restore -o /app

# The Debian image, not Alpine: the API needs its time zone and Unicode (ICU) data.
FROM mcr.microsoft.com/dotnet/aspnet:8.0
WORKDIR /app
COPY --from=build /app .
RUN rm -f appsettings.Development.json
USER $APP_UID
EXPOSE 8080
ENTRYPOINT ["dotnet", "Authentic.Api.dll"]
