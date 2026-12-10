import { ApplicationConfig, inject, provideAppInitializer, provideBrowserGlobalErrorListeners, SecurityContext } from '@angular/core';
import { provideRouter } from '@angular/router';
import { bcwsDatamartAppRoutes } from './bcws-datamart-app.routes';
import { provideMarkdown, SANITIZE } from 'ngx-markdown';
import { DatamartRestApiService } from './services/datamart-rest-api.service';
import { CodeTableService } from './services/code-table.service';
import { applyApiDescriptions, DailyWeatherDefs, HourlyWeatherDefs, WeatherStationDefs } from './api-types';
import { SnackbarUtilService } from '@bcgov/nr-ngx-component-lib';

// Populate attribute descriptions from the REST endpoint's OpenAPI document before the app starts.
// If it can't be fetched, the app starts anyway with the hard-coded descriptions.
function loadApiDescriptions() {
    let datamartRestApiService = inject( DatamartRestApiService )
    let codeTableService = inject( CodeTableService )
    let snackbarUtilService = inject( SnackbarUtilService )

    return datamartRestApiService.getApiDescriptions()
        .then( descriptions => {
            applyApiDescriptions( WeatherStationDefs, descriptions[ 'weather_stations' ] )
            applyApiDescriptions( DailyWeatherDefs, descriptions[ 'daily_weather' ] )
            applyApiDescriptions( HourlyWeatherDefs, descriptions[ 'hourly_weather' ] )
            codeTableService.applyApiDescriptions( descriptions )
        } )
        .catch( err => {
            snackbarUtilService.error( 'Unable to load attribute descriptions' )
            console.warn( 'Unable to load API descriptions', err )
        } )
}

export const bcwsDatamartAppConfig: ApplicationConfig = {
    providers: [
        provideBrowserGlobalErrorListeners(),
        provideRouter( bcwsDatamartAppRoutes ),
        provideMarkdown( {
            sanitize: {
                provide: SANITIZE,
                useValue: SecurityContext.NONE
            }
        } ),
        provideAppInitializer( loadApiDescriptions ),
    ]
};
